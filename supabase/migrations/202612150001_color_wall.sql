-- Apply only to Sisi's dedicated Supabase project. Do not expose the sisi schema via PostgREST.
begin;
create schema sisi;
revoke all on schema sisi from public, anon, authenticated;
create table sisi.members (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check(char_length(name) between 1 and 40),
  avatar text, pending_avatar text
);
create table sisi.posts (
  id uuid primary key, author uuid not null references sisi.members on delete cascade,
  day date not null, hue text not null check(char_length(hue) between 1 and 32),
  colors integer[] not null check(cardinality(colors)=3 and array_position(colors,null) is null and 0 <= all(colors) and 16777215 >= all(colors)),
  city text not null check(char_length(city)<=48), caption text not null check(char_length(caption)<=350),
  photos text[] not null check(cardinality(photos)=3), video text,
  status text not null default 'pending' check(status in ('pending','approved','rejected')),
  revision uuid not null default gen_random_uuid(),
  created timestamptz not null default clock_timestamp()
);
create index wall_cursor on sisi.posts(created desc,id desc);
create index portfolio on sisi.posts(author,created desc);
create table sisi.edges (
  owner uuid references sisi.members on delete cascade, peer uuid references sisi.members on delete cascade,
  kind text check(kind in ('follow','block')), primary key(owner,peer,kind), check(owner<>peer)
);
create table sisi.hearts (
  owner uuid references sisi.members on delete cascade, post uuid references sisi.posts on delete cascade,
  primary key(owner,post)
);
create index post_hearts on sisi.hearts(post);
create table sisi.comments (
  id uuid primary key, author uuid not null references sisi.members on delete cascade,
  post uuid not null references sisi.posts on delete cascade,
  body text not null check(char_length(body) between 1 and 350), created timestamptz not null default clock_timestamp()
);
create index post_comments on sisi.comments(post,created);
create table sisi.letters (
  id uuid primary key, author uuid not null references sisi.members on delete cascade,
  recipient uuid not null references sisi.members on delete cascade,
  body text not null check(char_length(body) between 1 and 1000),
  seen boolean not null default false, created timestamptz not null default clock_timestamp(), check(author<>recipient)
);
create index sent on sisi.letters(author,recipient,created desc);
create index received on sisi.letters(recipient,author,created desc);
create table sisi.reports (
  reporter uuid references sisi.members on delete cascade,
  kind text check(kind in ('post','comment','message','profile')), target uuid,
  reason text not null check(char_length(reason) between 1 and 120),
  created timestamptz not null default now(), resolved timestamptz,
  primary key(reporter,kind,target)
);
create table sisi.media_cleanup (path text primary key, queued timestamptz default now());
create index cleanup_due on sisi.media_cleanup(queued);
create index review_backlog on sisi.posts(created) where status='pending';
create index report_backlog on sisi.reports(created) where resolved is null;
create table sisi.filtered_terms(term text primary key check(length(term)>0));
insert into sisi.filtered_terms values ('http://'), ('https://'), ('www.'), ('kill yourself'), ('send nudes'), ('去死'), ('裸聊');

revoke all on all tables in schema sisi from public, anon, authenticated;
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname='sisi' loop
    execute format('alter table sisi.%I enable row level security',t);
  end loop;
end $$;

create function sisi.hidden(who uuid, what text, obj uuid) returns boolean language sql stable
set search_path = pg_catalog, sisi, pg_temp as $$
  select exists(select 1 from reports where reporter=who and kind=what and target=obj)
$$;
create function sisi.blocked(a uuid, b uuid) returns boolean language sql stable
set search_path = pg_catalog, sisi, pg_temp as $$
  select exists(select 1 from edges where kind='block' and
    ((owner=a and peer=b) or (owner=b and peer=a))) or hidden(a,'profile',b) or hidden(b,'profile',a)
$$;
create function sisi.visible(viewer uuid, card uuid) returns boolean language sql stable
set search_path = pg_catalog, sisi, pg_temp as $$
  select exists(select 1 from posts p where p.id=card and p.status='approved'
      and not blocked(viewer,p.author) and not hidden(viewer,'post',card))
$$;
create function sisi.active_member() returns boolean language sql stable security definer
set search_path = pg_catalog, sisi, pg_temp as $$
  select exists(select from auth.users u where u.id=auth.uid())
$$;
create function sisi.media_visible(object_key text) returns boolean language sql stable security definer
set search_path = pg_catalog, sisi, pg_temp as $$
  select active_member() and (
   exists(select 1 from posts p where (object_key=any(p.photos) or object_key=p.video)
         and (p.author=auth.uid() or visible(auth.uid(),p.id)))
   or exists(select 1 from members m where m.avatar=object_key and not blocked(auth.uid(),m.id))
   or split_part(object_key,'/',1)=auth.uid()::text)
$$;
revoke all on all functions in schema sisi from public, anon, authenticated;
grant usage on schema sisi to authenticated;
grant execute on function sisi.active_member() to authenticated;
grant execute on function sisi.media_visible(text) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('walks','walks',false,25000000,array['image/jpeg','video/mp4']);
create policy "Upload a new find" on storage.objects for insert to authenticated with check (
  bucket_id='walks' and sisi.active_member() and split_part(name,'/',1)=auth.uid()::text and
  name ~ '^[0-9a-f-]{36}/([0-9a-f-]{36}/([012]\.jpg|clip\.mp4)|portrait/[0-9a-f-]{36}\.jpg)$'
);
create policy "Read visible walks" on storage.objects for select to authenticated
 using (bucket_id='walks' and sisi.media_visible(name));

create function sisi.queue_media() returns trigger language plpgsql security definer
set search_path=pg_catalog,sisi,pg_temp as $$
begin
  if tg_table_name='posts' then
    insert into media_cleanup(path) select f from unnest(array_append(old.photos,old.video)) f where f is not null on conflict do nothing;
  else
    if old.avatar is not null and (tg_op='DELETE' or old.avatar is distinct from new.avatar) then
      insert into media_cleanup(path) values(old.avatar) on conflict do nothing;
    end if;
    if old.pending_avatar is not null and (tg_op='DELETE' or
       (old.pending_avatar is distinct from new.pending_avatar and old.pending_avatar is distinct from new.avatar)) then
      insert into media_cleanup(path) values(old.pending_avatar) on conflict do nothing;
    end if;
  end if;
  return old;
end $$;
revoke all on function sisi.queue_media() from public, anon, authenticated;
create trigger clean_post after delete on sisi.posts for each row execute function sisi.queue_media();
create trigger clean_member after delete or update on sisi.members for each row execute function sisi.queue_media();

create function public.color_wall(action text, payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  me uuid := auth.uid();
  other uuid := (payload->>'id')::uuid;
  op uuid := (payload->>'key')::uuid;
  content text := btrim(coalesce(payload->>'text',''));
  kind_arg text := payload->>'kind';
  base text;
  files text[];
  movie text;
  result jsonb;
begin
  if me is null or not exists (select 1 from auth.users u where u.id=me) then
    raise exception 'sign_in_required';
  end if;
  insert into members(id,name) values(me,'Walker '||left(me::text,6)) on conflict do nothing;

  if action in ('follow','block','unblock','send','read','thread') or (action='report' and kind_arg='profile') then
    if other is null or other=me then raise exception 'invalid_peer'; end if;
    perform pg_advisory_xact_lock(hashtextextended(least(me,other)::text||greatest(me,other)::text,0));
  end if;
  if action in ('portrait','submit','send','comment','report','name','editPost','editComment') then
    perform pg_advisory_xact_lock(hashtextextended(me::text,1));
  end if;
  if action='send' and not exists(select from letters where id=op and author=me)
     and (select count(*) from letters where author=me and created>now()-interval '1 minute') >= 40 then
    raise exception 'slow_down';
  elsif action='comment' and not exists(select from comments where id=op and author=me)
     and (select count(*) from comments where author=me and created>now()-interval '1 minute') >= 12 then
    raise exception 'slow_down';
  end if;
  if action in ('name','submit','comment','send','editComment','editPost') then
    if exists(select 1 from filtered_terms where strpos(lower(concat_ws(' ',content,payload->>'city',payload->>'caption',payload->>'hue')),lower(term))>0) then
      raise exception 'filtered';
    end if;
  end if;
  case action
  when 'person' then
    if blocked(me,other) then raise exception 'unavailable'; end if;
    select jsonb_build_object('id',m.id,'name',m.name,'avatar',m.avatar,'blocked',false,
      'following',exists(select from edges where owner=me and peer=other and kind='follow'),
      'follows',exists(select from edges where owner=other and peer=me and kind='follow'))
      into strict result from members m where m.id=other;
    return result;
  when 'blocked' then
    return coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'name',m.name,'blocked',true,'following',false,'follows',false))
       from members m join edges e on e.peer=m.id where e.owner=me and e.kind='block'),'[]');
  when 'name' then
    update members set name=content where id=me;
  when 'portrait' then
    if exists(select from media_cleanup where path=payload->>'path') then raise exception 'expired_upload'; end if;
    if not exists(select 1 from storage.objects where bucket_id='walks' and name=payload->>'path'
      and name like me::text||'/portrait/%' and owner_id=me::text) then raise exception 'missing_upload'; end if;
    update members set pending_avatar=payload->>'path' where id=me;
  when 'follow' then
    if blocked(me,other) then raise exception 'unavailable'; end if;
    if (payload->>'on')::boolean then
      insert into edges values(me,other,'follow') on conflict do nothing;
    else
      delete from edges where owner=me and peer=other and kind='follow';
    end if;
  when 'block' then
    insert into edges values(me,other,'block') on conflict do nothing;
    delete from edges where kind='follow' and ((owner=me and peer=other) or (owner=other and peer=me));
  when 'unblock' then
    delete from edges where owner=me and peer=other and kind='block';
  when 'exists' then
    return to_jsonb(exists(select from posts where id=other and author=me));
  when 'submit' then
    if exists(select from posts where id=other and author=me) then return 'true'; end if;
    if (select count(*) from posts where author=me and created>now()-interval '1 hour') >= 12 then
      raise exception 'slow_down';
    end if;
    base := me::text||'/'||other::text||'/';
    files := array[base||'0.jpg',base||'1.jpg',base||'2.jpg'];
    if (payload->>'video')::boolean then movie := base||'clip.mp4'; end if;
    if exists(select from media_cleanup where path=any(files) or path=movie) then raise exception 'expired_upload'; end if;
    if (select count(*) from storage.objects where bucket_id='walks' and owner_id=me::text
        and (name=any(files) or name=movie)) <> (case when movie is null then 3 else 4 end)
        then raise exception 'missing_upload'; end if;
    insert into posts(id,author,day,hue,colors,city,caption,photos,video)
    values(other,me,(payload->>'day')::date,payload->>'hue',
        array(select value::int from jsonb_array_elements_text(payload->'colors')),
        payload->>'city',payload->>'caption',files,movie);
  when 'editPost' then
    update posts set caption=content,status='pending',revision=gen_random_uuid() where id=other and author=me;
    if not found then raise exception 'unavailable'; end if;
  when 'deletePost' then
    delete from posts where author=me and id=other;
  when 'wall' then
    select jsonb_agg(to_jsonb(row_data) order by row_data.created desc,row_data.id desc) into result from (
      select p.*,m.name,exists(select from hearts h where h.post=p.id and h.owner=me) as liked,
        (select count(*) from hearts h where h.post=p.id and not blocked(me,h.owner)) as likes,
        (select count(*) from comments c where c.post=p.id and not blocked(me,c.author) and not hidden(me,'comment',c.id)) as replies
      from posts p join members m on p.author=m.id
      where (visible(me,p.id) or (p.author=me and (payload ? 'author' or other is not null)))
        and (other is null or p.id=other)
        and (not (payload ? 'author') or p.author=(payload->>'author')::uuid)
        and (not (payload ? 'hue') or p.hue=payload->>'hue')
        and (not (payload ? 'before') or (p.created,p.id) <
           (select b.created,b.id from posts b where b.id=(payload->>'before')::uuid))
      order by p.created desc,p.id desc limit 10) row_data;
    return coalesce(result,'[]');
  when 'like' then
    if not visible(me,other) then raise exception 'unavailable'; end if;
    if (payload->>'on')::boolean then
      insert into hearts values(me,other) on conflict do nothing;
    else delete from hearts where owner=me and post=other; end if;
  when 'comments' then
    if not visible(me,other) then raise exception 'unavailable'; end if;
    return coalesce((select jsonb_agg(to_jsonb(q) order by q.created desc) from
       (select c.*,m.name from comments c join members m on c.author=m.id
        where c.post=other and not blocked(me,c.author) and not hidden(me,'comment',c.id)
        order by c.created desc limit 100) q),'[]');
  when 'comment' then
    if not visible(me,other) then raise exception 'unavailable'; end if;
    insert into comments(id,post,author,body) values(op,other,me,content) on conflict do nothing;
    if not exists(select from comments where id=op and post=other and author=me and body=content) then raise exception 'retry_changed'; end if;
  when 'editComment' then
    update comments set body=content where author=me and id=other and visible(me,post);
    if not found then raise exception 'unavailable'; end if;
  when 'deleteComment' then
    delete from comments where author=me and id=other;
  when 'send' then
    if blocked(me,other) or not exists(select from edges where owner=me and peer=other and kind='follow')
        or not exists(select from edges where owner=other and peer=me and kind='follow')
       then raise exception 'mutual_required'; end if;
    insert into letters(id,author,recipient,body) values(op,me,other,content) on conflict do nothing;
    if not exists(select from letters where id=op and author=me and recipient=other and body=content) then raise exception 'retry_changed'; end if;
  when 'thread' then
    if blocked(me,other) then raise exception 'unavailable'; end if;
    -- Keep only currently visible IDs on the client, including after moderation or reconnect.
    with recent as (
      select l.*,m.name from letters l join members m on m.id=l.author
       where ((l.author=me and l.recipient=other) or (l.recipient=me and l.author=other))
        and not hidden(me,'message',l.id)
       order by l.created desc,l.id desc limit 100
    )
    select jsonb_build_object(
      'can_send',exists(select from edges where owner=me and peer=other and kind='follow')
             and exists(select from edges where owner=other and peer=me and kind='follow'),
      'order',coalesce(jsonb_agg(q.id order by q.created desc,q.id desc),'[]'),
      'read',coalesce(jsonb_agg(q.id) filter(where q.seen),'[]'),
      'lines',coalesce(jsonb_agg(to_jsonb(q)) filter(where not (coalesce(payload->'known','[]'::jsonb) ? q.id::text)),'[]')
    ) into result from recent q;
    return result;
  when 'read' then
    if blocked(me,other) then raise exception 'unavailable'; end if;
    update letters set seen=true where author=other and recipient=me and not seen
      and created<=(select created from letters where id=op and author=other and recipient=me);
  when 'inbox' then
    return coalesce((select jsonb_agg(to_jsonb(q) order by q.created desc) from (
       select distinct on (m.id) m.id as user_id,m.name,l.body,l.created,
          count(*) filter(where l.recipient=me and not l.seen) over(partition by m.id) unread
       from letters l join members m on m.id=case when l.author=me then l.recipient else l.author end
       where me in (l.author,l.recipient) and not blocked(me,m.id) and not hidden(me,'message',l.id)
       order by m.id,l.created desc) q),'[]');
  when 'report' then
    if not (case kind_arg
      when 'post' then visible(me,other)
      when 'profile' then exists(select from members where id=other and id<>me)
      when 'comment' then exists(select from comments where id=other and visible(me,post))
      when 'message' then exists(select from letters where recipient=me and id=other)
      else false end) then raise exception 'unavailable'; end if;
    insert into reports(reporter,kind,target,reason) values(me,kind_arg,other,payload->>'reason') on conflict do nothing;
  else raise exception 'unknown_action';
  end case;
  return 'true'::jsonb;
end $$;
revoke all on function public.color_wall(text,jsonb) from public,anon;
grant execute on function public.color_wall(text,jsonb) to authenticated;
-- Run from the private SQL console only. Review the precise version viewed by the moderator.
create function sisi.review_card(card uuid, expected uuid, approve boolean) returns void
language plpgsql set search_path=pg_catalog,sisi,pg_temp as $$
begin
  update posts set status=case when approve then 'approved' else 'rejected' end
    where id=card and revision=expected and status='pending';
  if not found then raise exception 'review_outdated'; end if;
end $$;
create function sisi.review_portrait(member_id uuid, expected text, approve boolean) returns void
language plpgsql set search_path=pg_catalog,sisi,pg_temp as $$
begin
  update members set avatar=case when approve then pending_avatar else avatar end, pending_avatar=null
    where id=member_id and pending_avatar=expected;
  if not found then raise exception 'review_outdated'; end if;
end $$;
create function sisi.resolve_report(category text, item uuid, remove_content boolean) returns void
language plpgsql set search_path=pg_catalog,sisi,pg_temp as $$
begin
  update reports set resolved=clock_timestamp() where kind=category and target=item and resolved is null;
  if not found then raise exception 'no_pending_report'; end if;
  if remove_content then
    case category
      when 'post' then delete from posts where id=item;
      when 'comment' then delete from comments where id=item;
      when 'message' then delete from letters where id=item;
      when 'profile' then update members set name='Walker '||left(id::text,6),avatar=null,pending_avatar=null where id=item;
      else raise exception 'invalid_category';
    end case;
  end if;
end $$;
revoke all on function sisi.review_card(uuid,uuid,boolean), sisi.review_portrait(uuid,text,boolean),
  sisi.resolve_report(text,uuid,boolean) from public,anon,authenticated;
commit;
