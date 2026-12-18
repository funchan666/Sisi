-- Sisi only. Existing identifiers, prices, wallets and user content stay in place.
begin;
create table sisi.erasure (
  member uuid primary key, receipt uuid unique not null, started timestamptz not null default now(),
  finished timestamptz, attempt int not null default 0, due timestamptz not null default now(),
  ticket uuid unique, issued timestamptz
);
create table sisi.media_budget (
  member uuid references auth.users on delete cascade, day date, direction text,
  bytes bigint not null, requests int not null, primary key(member,day,direction)
);
create table sisi.health (
  slot timestamptz, topic text, events int not null default 1, primary key(slot,topic)
);
alter table sisi.erasure enable row level security;
alter table sisi.media_budget enable row level security;
alter table sisi.health enable row level security;
revoke all on sisi.erasure,sisi.media_budget,sisi.health from public,anon,authenticated;

create function sisi.signal(topic_name text) returns void language plpgsql
set search_path=pg_catalog,sisi,pg_temp as $$
declare n int;
begin
  if topic_name not in ('signin','store','media','post','messages','erasure','crash','quota','notification','archive')
      or topic_name is null then raise exception 'invalid_topic'; end if;
  insert into health(slot,topic) values(date_bin('15 minutes',now(),'2000-01-01'::timestamptz),topic_name)
    on conflict(slot,topic) do update set events=health.events+1 returning events into n;
  if n in (5,25,100) then raise warning 'Sisi: % failures in 15 minutes: %',topic_name,n; end if;
end $$;
revoke all on function sisi.signal(text) from public,anon,authenticated;
create function public.sisi_signal(topic_name text) returns void language sql security definer set search_path='' as $$
  select sisi.signal(topic_name)
$$;
revoke all on function public.sisi_signal(text) from public,anon,authenticated;
grant execute on function public.sisi_signal(text) to service_role;

create or replace function sisi.active_member() returns boolean language sql stable security definer
set search_path=pg_catalog,sisi,pg_temp as $$
  select exists(select from auth.users u where u.id=auth.uid())
     and not exists(select from erasure e where e.member=auth.uid())
$$;

-- Only a verified Auth principal may enqueue. A random receipt only reveals the phase.
create function public.sisi_erase(mode text, code uuid, subject uuid default null) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare job erasure;
begin
  if mode='begin' then
    perform pg_advisory_xact_lock(hashtextextended(subject::text,9));
    if not exists(select from auth.users where id=subject) then raise exception 'missing_member'; end if;
    insert into erasure(member,receipt) values(subject,code)
      on conflict(member) do update set receipt=erasure.receipt returning * into job;
    -- Atomic visibility cutoff. Cascades erase conversations, relationships and posts.
    delete from members where id=subject;
    delete from public.sisi_wallets where owner=subject;
    return jsonb_build_object('state','accepted','receipt',job.receipt);
  elsif mode='status' then
    select * into job from erasure where receipt=code;
    return jsonb_build_object('state',case when not found then 'unknown'
        when job.finished is null then 'accepted' else 'complete' end);
  elsif mode='claim' then
    update erasure set ticket=null,attempt=attempt+1,
      due=now()+make_interval(mins=>least(60,2+attempt*3))
      where ticket=code and issued>now()-interval '2 minutes' and finished is null returning * into job;
    if not found then raise exception 'invalid_ticket'; end if;
    return jsonb_build_object('member',job.member,'receipt',job.receipt);
  elsif mode='complete' then
    update erasure set finished=now(),ticket=null
     where receipt=code and member=subject and not exists(select from auth.users where id=subject)
      and not exists(select from storage.objects where bucket_id in ('walks','walks-recovery')
                     and split_part(name,'/',1)=subject::text);
    if not found then raise exception 'incomplete'; end if;
    return '{"state":"complete"}';
  end if;
  raise exception 'invalid_mode';
end $$;
revoke all on function public.sisi_erase(text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.sisi_erase(text,uuid,uuid) to service_role;

create function sisi.retry_erasure() returns void language plpgsql
set search_path=pg_catalog,sisi,pg_temp as $$
declare job erasure;
begin
  for job in
    with candidates as (
      select member from erasure where finished is null and due<=now()
        order by due limit 4 for update skip locked
    ) update erasure e set issued=now(), ticket=gen_random_uuid(),due=now()+interval '3 minutes'
        from candidates c where e.member=c.member returning e.*
  loop
    perform net.http_post(url:='https://pwkzbusigaucjgygybro.supabase.co/functions/v1/remove-account',
      body:='{}'::jsonb,headers:=jsonb_build_object('x-sisi-ticket',job.ticket),timeout_milliseconds:=45000);
    if job.attempt>=3 then perform signal('erasure'); end if;
  end loop;
  delete from erasure where finished<now()-interval '30 days';
  delete from health where slot<now()-interval '14 days';
  delete from media_budget where day<current_date-1;
end $$;
revoke all on function sisi.retry_erasure() from public,anon,authenticated;
select cron.schedule('sisi-retry-erasure','* * * * *','select sisi.retry_erasure()');

-- Serialize erasure against member creation. Retain the exact deployed wall/filter definitions.
do $patch$
declare f regprocedure; src text; old_src text;
begin
  foreach f in array array['public.color_wall(text,jsonb)'::regprocedure,
    'sisi.social(text,jsonb)'::regprocedure,'sisi.coin_book(text,jsonb)'::regprocedure] loop
    old_src:=pg_get_functiondef(f);
    src:=replace(old_src,E'begin\n',E'begin\n  if auth.uid() is not null then\n    perform pg_advisory_xact_lock_shared(hashtextextended(auth.uid()::text,9));\n    if not sisi.active_member() then raise exception ''sign_in_required''; end if;\n  end if;\n');
    if src=old_src then raise exception 'unexpected function %',f; end if;
    if f='public.color_wall(text,jsonb)'::regprocedure then
      if position('and created<=(select created from letters' in src)=0 then raise exception 'unexpected read predicate'; end if;
      src:=replace(src,'and created<=(select created from letters where id=op and author=other and recipient=me);',
        'and id=op and not hidden(me,''message'',id);');
      if position('and created<=(select created from letters' in src)>0 then raise exception 'read guard mismatch'; end if;
      src:=replace(src,'case action' || E'\n' || '  when ''person''', $inputs$
  if action in ('name','send','comment','editComment') and content !~ '[^[:space:]]' then
    raise exception 'empty_text';
  end if;
  if action='submit' and (coalesce(payload->>'hue','') !~ '[^[:space:]]'
     or jsonb_array_length(payload->'colors') is distinct from 3) then raise exception 'invalid_card'; end if;
  case action
  when 'person'$inputs$);
      if position('invalid_card' in src)=0 then raise exception 'wall guard mismatch'; end if;
    elsif f='sisi.coin_book(text,jsonb)'::regprocedure then
      src:=replace(src,'who := (payload->>''owner'')::uuid;', $payment$
    who := (payload->>'owner')::uuid;
    perform pg_advisory_xact_lock_shared(hashtextextended(who::text,9));
    if exists(select from erasure where member=who) or not exists(select from auth.users where id=who) then
      return '{"result":"closed"}'::jsonb;
    end if;$payment$);
      src:=replace(src,$pattern$action in ('credit','refund')$pattern$,$pattern$action in ('credit','refund','reverse')$pattern$);
      src:=replace(src,$pattern$when 'credit','refund' then$pattern$,$pattern$when 'credit','refund','reverse' then$pattern$);
      src:=replace(src,$pattern$    if action='refund' then$pattern$,$fix$
    -- A later signed reversal wins even if Apple retries the old refund or sale.
    if exists(select from coin_moves where ref='restore:'||k) then
      result:='duplicate';
    elsif action='reverse' then
      if not exists(select from coin_moves where ref=k) then
        insert into coin_moves(ref,owner,kind,delta,test) values(k,who,code,amount,test_mode);
        if test_mode then w.sandbox:=w.sandbox+amount; else w.balance:=w.balance+amount; end if;
        w.revision:=w.revision+1;
      end if;
      select coalesce(-min(delta),0) into amount from coin_moves where ref='void:'||k;
      insert into coin_moves(ref,owner,kind,delta,test) values('restore:'||k,who,code,amount,test_mode);
      if test_mode then w.sandbox:=w.sandbox+amount; else w.balance:=w.balance+amount; end if;
      w.revision:=w.revision+1;
      result:='recorded';
    elsif action='refund' then$fix$);
      src:=replace(src,$pattern$then raise exception 'refunded'; end if;$pattern$,
        $pattern$then result:='refunded'; end if;
    if result='ok' then$pattern$);
      src:=replace(src,$pattern$else result:='duplicate'; end if;$pattern$,
        $pattern$else result:='duplicate'; end if;
    end if;$pattern$);
      if position('closed' in src)=0 or position('result:=''refunded''' in src)=0 or position('restore:' in src)=0
         then raise exception 'payment guard mismatch'; end if;
    end if;
    execute src;
  end loop;
end $patch$;

create function public.sisi_history(test_mode boolean, before_at timestamptz default null, before_ref text default null)
returns jsonb language sql stable security definer set search_path=pg_catalog,sisi,pg_temp as $$
  select coalesce(jsonb_agg(to_jsonb(m) order by m.created desc,m.ref desc),'[]') from (
    select ref,created,kind,delta from coin_moves where owner=auth.uid() and active_member()
      and (test=test_mode or kind='welcome')
      and (before_at is null or (created,ref)<(before_at,before_ref))
      order by created desc,ref desc limit 30
  ) m
$$;
revoke all on function public.sisi_history(boolean,timestamptz,text) from public,anon;
grant execute on function public.sisi_history(boolean,timestamptz,text) to authenticated;

-- Cursor is the immutable pair (created,id), unaffected by deletion of the boundary message.
create function public.sisi_thread(peer uuid, known uuid[] default '{}', before_at timestamptz default null,
    before_id uuid default null, seen_ids uuid[] default null) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare me uuid:=auth.uid(); result jsonb;
begin
  if not active_member() or me=peer or peer is null or cardinality(known)>60 or cardinality(seen_ids)>60
      or (before_at is null)<>(before_id is null) then raise exception 'invalid_request'; end if;
  perform pg_advisory_xact_lock(hashtextextended(least(me,peer)::text||greatest(me,peer)::text,0));
  if blocked(me,peer) or not exists(select from members where id=peer) then raise exception 'unavailable'; end if;
  if seen_ids is not null then
    update letters l set seen=true where l.recipient=me and l.author=peer and not l.seen
      and l.id=any(seen_ids) and not hidden(me,'message',l.id);
    return 'true';
  end if;
  with recent as materialized (
    select l.*,m.name from letters l join members m on m.id=l.author
    where ((l.author=me and l.recipient=peer) or (l.recipient=me and l.author=peer))
      and not hidden(me,'message',l.id) and (before_at is null or (l.created,l.id)<(before_at,before_id))
      order by l.created desc,l.id desc limit 61
  ), page as (select * from recent order by created desc,id desc limit 60)
  select jsonb_build_object(
    'can_send',exists(select from edges e where e.owner=me and e.peer=sisi_thread.peer and kind='follow')
          and exists(select from edges e where e.owner=sisi_thread.peer and e.peer=me and kind='follow'),
    'has_more',(select count(*)>60 from recent),
    'order',coalesce(jsonb_agg(q.id order by q.created desc,q.id desc),'[]'),
    'read',coalesce(jsonb_agg(q.id) filter(where q.seen),'[]'),
    'lines',coalesce(jsonb_agg(to_jsonb(q)) filter(where not q.id=any(known)),'[]')
  ) into result from page q;
  return result;
end $$;
revoke all on function public.sisi_thread(uuid,uuid[],timestamptz,uuid,uuid[]) from public,anon;
grant execute on function public.sisi_thread(uuid,uuid[],timestamptz,uuid,uuid[]) to authenticated;

-- Limits count issued grants, including retries, even after the original is deleted.
create function public.sisi_media(subject uuid, kind text, object_key text, amount bigint default 0)
returns boolean language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare c bigint; ceiling bigint; max_count int; accepted bool; folder text;
begin
  perform pg_advisory_xact_lock_shared(hashtextextended(subject::text,9));
  if not exists(select from auth.users where id=subject) or exists(select from erasure where member=subject)
    then raise exception 'sign_in_required'; end if;
  if kind='upload' then
    if split_part(object_key,'/',1)<>subject::text or
       object_key !~ '^[0-9a-f-]{36}/([0-9a-f-]{36}/([012]\.jpg|clip\.mp4)|portrait/[0-9a-f-]{36}\.jpg)$'
       or amount not between 1 and (case when right(object_key,4)='.jpg' then 8000000 else 25000000 end)
       or exists(select from media_cleanup where path=object_key) then raise exception 'invalid_upload'; end if;
    c:=amount; ceiling:=150000000; max_count:=100;
  elsif kind in ('walk','program') then
    folder:=case when kind='walk' then 'walks' else 'sisi-programs' end;
    if kind='walk' and not (
       split_part(object_key,'/',1)=subject::text
       or exists(select from posts p where (object_key=any(p.photos) or object_key=p.video)
                  and (p.author=subject or visible(subject,p.id)))
       or exists(select from members m where m.avatar=object_key and not blocked(subject,m.id))
    ) then raise exception 'unavailable'; end if;
    if kind='program' and object_key !~ '^([a-z0-9-]+-[0-9a-f]{12}\.(jpg|mp4|m4a|mp3)|programs-v3\.json)$'
       then raise exception 'invalid_key'; end if;
    select (metadata->>'size')::bigint into strict c from storage.objects where bucket_id=folder and name=object_key;
    if c is null or c<=0 then raise exception 'missing_object'; end if;
    ceiling:=case when kind='program' then 500000000 else 300000000 end; max_count:=2500;
  else raise exception 'invalid_kind'; end if;
  insert into media_budget as b values(subject,(now() at time zone 'UTC')::date,kind,c,1)
    on conflict(member,day,direction) do update set bytes=b.bytes+c,requests=b.requests+1
    where b.bytes+c<=ceiling and b.requests<max_count returning true into accepted;
  if accepted is null then perform signal('quota'); end if;
  return coalesce(accepted,false);
end $$;
revoke all on function public.sisi_media(uuid,text,text,bigint) from public,anon,authenticated;
grant execute on function public.sisi_media(uuid,text,text,bigint) to service_role;
notify pgrst,'reload schema';
commit;
