alter table sisi.walk_audience add column joined_at timestamptz;
update sisi.walk_audience set joined_at=touched;
alter table sisi.walk_audience alter column joined_at set not null;
create index walk_host_order on sisi.walk_audience(room,joined_at,member);

create or replace function sisi.walk_dispatch(action text,payload jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  me uuid:=auth.uid();
  channel text:=payload->>'room';
  ticket uuid;
  event_id uuid;
  event_type text;
  value_text text;
  reason_text text;
  moment timestamptz;
  viewers jsonb;
  host jsonb;
  recent jsonb;
  total integer;
begin
  if me is null then raise exception 'sign_in_required'; end if;
  if action is null or action not in ('join','sync','send','leave','report','remove')
    or jsonb_typeof(payload) is distinct from 'object' or pg_column_size(payload)>2048
    or channel is null or channel not in ('neon','bloom','cafe') then raise exception 'invalid_request'; end if;
  ticket:=(payload->>'visit')::uuid;
  if ticket is null then raise exception 'invalid_visit'; end if;
  perform pg_advisory_xact_lock_shared(hashtextextended(me::text,9));
  if not active_member() then raise exception 'sign_in_required'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text,47));
  moment:=clock_timestamp();
  if action='leave' then
    delete from walk_audience where member=me and room=channel and visit=ticket;
    return 'true'::jsonb;
  elsif action='join' then
    insert into members(id,name) values(me,'Walker '||left(me::text,6)) on conflict do nothing;
    insert into walk_audience as a(member,room,visit,touched,joined_at) values(me,channel,ticket,moment,moment)
      on conflict(member) do update set visit=excluded.visit,room=excluded.room,touched=excluded.touched,
        joined_at=case when a.room=excluded.room and a.visit=excluded.visit
          and a.touched>moment-interval '22 seconds' then a.joined_at else moment end;
  elsif action in ('report','remove') then
    event_id:=(payload->>'id')::uuid;
    if action='remove' then
      update walk_events set removed=true where id=event_id and room=channel and author=me;
      if not found then raise exception 'unavailable'; end if;
    else
      reason_text:=payload->>'reason';
      if reason_text is null or reason_text not in ('Privacy or location','Harassment or threats','Hate or discrimination',
        'Child safety','Sexual content','Impersonation','Stolen work','Spam','Other unsafe content')
        then raise exception 'invalid_reason'; end if;
      if not exists(select from walk_events e where e.id=event_id and e.room=channel
        and e.author<>me and not blocked(me,e.author) and e.created>moment-interval '24 hours')
        then raise exception 'unavailable'; end if;
      insert into walk_reports(reporter,target,reason) values(me,event_id,reason_text) on conflict do nothing;
    end if;
    return 'true'::jsonb;
  else
    if not exists(select from walk_audience a where a.member=me and a.room=channel and a.visit=ticket
      and a.touched>moment-interval '30 seconds') then raise exception 'rejoin_room'; end if;
    update walk_audience set touched=moment,
      joined_at=case when touched<=moment-interval '22 seconds' then moment else joined_at end
      where member=me and touched<moment-interval '7 seconds';
  end if;

  if action='send' then
    event_id:=(payload->>'id')::uuid;
    event_type:=payload->>'kind';
    value_text:=btrim(payload->>'body');
    if event_id is null or event_type is null or event_type not in ('message','gift','color') or
       value_text is null or char_length(value_text) not between 1 and 80 or
       (event_type='gift' and value_text not in ('camera','postcard','trophy')) or
       (event_type='color' and value_text not in ('0','1','2')) then raise exception 'invalid_event'; end if;
    if value_text ~ '[[:cntrl:]]' or moderation_key(value_text) ~ '(https?:|www[.]|[[:alnum:]]+[.](com|org|net|io|me|co|app|ru|xyz)|@)' then
      raise exception 'filtered';
    end if;
    if not exists(select from walk_events e where e.id=event_id and e.author=me and e.room=channel
                   and e.kind=event_type and e.body=value_text) then
      if exists(select from walk_events e where e.author=me and e.created>moment-interval '1500 milliseconds')
        or (select count(*) from walk_events e where e.author=me and e.created>moment-interval '1 minute')>=18
        then raise exception 'slow_down'; end if;
      insert into walk_events(id,room,author,kind,body) values(event_id,channel,me,event_type,value_text);
    end if;
  end if;

  with active as materialized (
    select member,joined_at from walk_audience
     where room=channel and touched>moment-interval '22 seconds'
  ), present_members as materialized (
    select m.id,m.name,m.avatar,a.joined_at from active a join members m on m.id=a.member
     where not blocked(me,m.id)
  )
  select (select count(*) from present_members),
         (select jsonb_build_object('id',m.id,'name',m.name,'avatar',m.avatar) from present_members m
           where m.id=(select member from active order by joined_at,member limit 1)),
         coalesce((select jsonb_agg(jsonb_build_object('id',v.id,'name',v.name,'avatar',v.avatar) order by v.joined_at,v.id)
                   from (select * from present_members where id<>me order by joined_at,id limit 20) v),'[]')
    into total,host,viewers;
  select coalesce(jsonb_agg(to_jsonb(t) order by t.created,t.id),'[]') into recent
    from (select e.id,e.author,m.name,m.avatar,e.kind,e.body,e.created from walk_events e join members m on m.id=e.author
           where e.room=channel and e.created>moment-interval '90 seconds' and not e.removed
             and not blocked(me,e.author)
             and not exists(select from walk_reports r where r.reporter=me and r.target=e.id)
           order by e.created desc,e.id desc limit 16) t;
  return jsonb_build_object('now',extract(epoch from clock_timestamp()),'total',total,'host',host,'viewers',viewers,'events',recent);
end $$;
revoke all on function sisi.walk_dispatch(text,jsonb) from public,anon,authenticated;
notify pgrst,'reload schema';
