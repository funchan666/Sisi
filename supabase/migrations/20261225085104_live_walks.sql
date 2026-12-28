create table sisi.walk_audience (
  member uuid primary key references sisi.members(id) on delete cascade,
  room text not null check (room in ('neon','bloom','cafe')),
  visit uuid not null,
  touched timestamptz not null
);
create index walk_recent_visits on sisi.walk_audience(room,touched desc);

create table sisi.walk_events (
  id uuid primary key,
  author uuid not null references sisi.members(id) on delete cascade,
  room text not null check (room in ('neon','bloom','cafe')),
  kind text not null check (kind in ('message','gift','color')),
  body text not null check (char_length(body) between 1 and 80),
  created timestamptz not null default clock_timestamp(),
  removed boolean not null default false
);
create index walk_recent_events on sisi.walk_events(room,created desc);
create index walk_sender on sisi.walk_events(author,created desc);
create index walk_event_expiry on sisi.walk_events(created);

create table sisi.walk_reports (
  reporter uuid references sisi.members(id) on delete cascade,
  target uuid references sisi.walk_events(id) on delete cascade,
  reason text not null,
  created timestamptz not null default clock_timestamp(),
  resolved timestamptz,
  primary key(reporter,target)
);
create index walk_report_target on sisi.walk_reports(target);
alter table sisi.walk_audience enable row level security;
alter table sisi.walk_events enable row level security;
alter table sisi.walk_reports enable row level security;
revoke all on sisi.walk_audience,sisi.walk_events,sisi.walk_reports from public,anon,authenticated;
create trigger screen_walk_text before insert or update of body on sisi.walk_events
  for each row execute function sisi.check_community_text('body');
create or replace view sisi.review_queue with (security_invoker = true) as
  select 'report'::text as source, kind, target, null::uuid as revision,
         min(created) as created, count(*) as report_count,
         bool_or(reason in ('Child safety', 'Harassment or threats', 'Harassment')) as urgent
    from sisi.reports where resolved is null group by kind, target
  union all
  select 'submission', 'post', id, revision, created, 0, false
    from sisi.posts where status = 'pending'
  union all
  select 'submission', 'profile', id, null, null, 0, false
    from sisi.members where pending_avatar is not null
  union all
  select 'report','guide',target,null,min(created),count(*),
         bool_or(reason in ('Child safety','Harassment or threats'))
    from sisi.guide_reports where resolved is null group by target
  union all
  select 'report','live',target,null,min(created),count(*),
         bool_or(reason in ('Child safety','Harassment or threats'))
    from sisi.walk_reports where resolved is null group by target;
revoke all on sisi.review_queue from public,anon,authenticated;

create function sisi.resolve_live_report(item uuid, take_down boolean) returns void
language plpgsql security invoker set search_path=pg_catalog,sisi,pg_temp as $$
begin
  if take_down then update walk_events set removed=true where id=item; end if;
  update walk_reports set resolved=now() where target=item and resolved is null;
end $$;
revoke all on function sisi.resolve_live_report(uuid,boolean) from public,anon,authenticated;

create function sisi.live_walk(action text,payload jsonb) returns jsonb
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
    insert into walk_audience(member,room,visit,touched) values(me,channel,ticket,moment)
      on conflict(member) do update set visit=excluded.visit,room=excluded.room,touched=excluded.touched;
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
    update walk_audience set touched=moment where member=me and touched<moment-interval '7 seconds';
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

  with present_members as materialized (
    select m.id,m.name,m.avatar,a.touched from walk_audience a join members m on m.id=a.member
     where a.room=channel and a.touched>moment-interval '22 seconds' and not blocked(me,m.id)
  )
  select (select count(*) from present_members),
         coalesce((select jsonb_agg(jsonb_build_object('id',v.id,'name',v.name,'avatar',v.avatar) order by v.touched desc)
                   from (select * from present_members where id<>me order by touched desc limit 20) v),'[]')
    into total,viewers;
  select coalesce(jsonb_agg(to_jsonb(t) order by t.created,t.id),'[]') into recent
    from (select e.id,e.author,m.name,e.kind,e.body,e.created from walk_events e join members m on m.id=e.author
           where e.room=channel and e.created>moment-interval '90 seconds' and not e.removed
             and not blocked(me,e.author)
             and not exists(select from walk_reports r where r.reporter=me and r.target=e.id)
           order by e.created desc,e.id desc limit 16) t;
  return jsonb_build_object('now',extract(epoch from clock_timestamp()),'total',total,'viewers',viewers,'events',recent);
end $$;
revoke all on function sisi.live_walk(text,jsonb) from public,anon,authenticated;
grant execute on function sisi.live_walk(text,jsonb) to authenticated;
create function public.sisi_live_walk(action text,payload jsonb) returns jsonb
language sql security invoker set search_path='' as $$ select sisi.live_walk($1,$2) $$;
revoke all on function public.sisi_live_walk(text,jsonb) from public,anon,authenticated;
grant execute on function public.sisi_live_walk(text,jsonb) to authenticated;

select cron.schedule('sisi-live-expiry','*/10 * * * *',$purge$
  delete from sisi.walk_audience where touched<now()-interval '1 minute';
  delete from sisi.walk_events e where e.created<now()-interval '24 hours'
    and not exists(select from sisi.walk_reports r where r.target=e.id and r.resolved is null);
$purge$);
notify pgrst,'reload schema';
