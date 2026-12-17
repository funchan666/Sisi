begin;
create table sisi.room_saves (
  owner uuid references sisi.members(id) on delete cascade,
  room text check(room in ('blue-hour','market-light','vinyl-club','rain-letters')),
  saved boolean not null, primary key(owner,room)
);
alter table sisi.room_saves enable row level security;
revoke all on sisi.room_saves from public,anon,authenticated;
create index follows_incoming on sisi.edges(peer,owner) where kind='follow';
create index member_name on sisi.members(lower(name));
create index member_code on sisi.members(left(replace(id::text,'-',''),12));
create function sisi.social(action text,payload jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  me uuid := auth.uid();
  mode text := payload->>'mode';
  query_text text := lower(btrim(payload->>'query'));
  result jsonb;
begin
  if me is null or not sisi.active_member() then raise exception 'sign_in_required'; end if;
  insert into members(id,name) values(me,'Walker '||left(me::text,6)) on conflict do nothing;
  case action
  when 'rooms' then
    insert into room_saves(owner,room,saved)
      select me,r,true from jsonb_array_elements_text(payload->'import') r on conflict do nothing;
    if payload ? 'room' then
      insert into room_saves(owner,room,saved) values(me,payload->>'room',(payload->>'saved')::boolean)
        on conflict(owner,room) do update set saved=excluded.saved;
    end if;
    select jsonb_agg(room order by room) into result from room_saves where owner=me and saved;
  when 'people' then
    select jsonb_agg(to_jsonb(q) order by q.id) into result from (
      select m.id,m.name,m.avatar,false as blocked,a.peer is not null as following,b.owner is not null as follows
      from members m left join edges a on a.owner=me and a.peer=m.id and a.kind='follow'
      left join edges b on b.owner=m.id and b.peer=me and b.kind='follow'
      where m.id<>me and (not (payload ? 'after') or m.id>(payload->>'after')::uuid)
        and case mode
          when 'friends' then a.peer is not null and b.owner is not null
          when 'following' then a.peer is not null
          when 'followers' then b.owner is not null
          when 'find' then left(replace(m.id::text,'-',''),12)=query_text or
            (char_length(query_text) between 2 and 40 and lower(m.name)=query_text)
          else false end
        and not blocked(me,m.id) order by m.id limit 20) q;
  when 'feed' then
    select jsonb_agg(to_jsonb(q) order by q.created desc,q.id desc) into result from (
      select p.*,m.name,exists(select from hearts h where h.post=p.id and h.owner=me) as liked,
        (select count(*) from hearts h where h.post=p.id and not blocked(me,h.owner)) as likes,
        (select count(*) from comments c where c.post=p.id and not blocked(me,c.author) and not hidden(me,'comment',c.id)) as replies
      from posts p join members m on p.author=m.id
      where visible(me,p.id) and ((mode='following' and exists(select from edges where owner=me and peer=p.author and kind='follow'))
        or (mode='liked' and exists(select from hearts where owner=me and post=p.id)))
        and (not (payload ? 'before') or (p.created,p.id)<(select created,id from posts where id=(payload->>'before')::uuid))
      order by p.created desc,p.id desc limit 10) q;
  else raise exception 'unsupported';
  end case;
  return coalesce(result,'[]'::jsonb);
end $$;
revoke all on function sisi.social(text,jsonb) from public,anon;
grant execute on function sisi.social(text,jsonb) to authenticated;
create function public.sisi_social(action text,payload jsonb default '{}') returns jsonb
language sql security invoker set search_path='' as $$ select sisi.social($1,$2) $$;
revoke all on function public.sisi_social(text,jsonb) from public,anon;
grant execute on function public.sisi_social(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
