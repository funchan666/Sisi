create table public.sisi_entry (
  singleton boolean primary key default true check(singleton),
  preferred text not null default 'email' check(preferred in ('email','one_tap'))
);
alter table public.sisi_entry enable row level security;
revoke all on public.sisi_entry from public, anon, authenticated;
grant select(preferred) on public.sisi_entry to anon, authenticated;
create policy read_login_preference on public.sisi_entry for select to anon,authenticated using (singleton);
insert into public.sisi_entry default values;

do $patch$
declare
  src text := pg_get_functiondef('sisi.guides(text,jsonb)'::regprocedure);
  old_rule constant text := $old$on conflict(reporter,target) do update set reason=excluded.reason,created=now(),resolved=null
            where guide_reports.resolved is not null;$old$;
  new_rule constant text := $new$on conflict(reporter,target) do update set reason=excluded.reason,resolved=null,
            created=case when guide_reports.resolved is null then guide_reports.created else now() end
            where guide_reports.resolved is not null or
              (excluded.reason in ('Child safety','Harassment or threats') and
               guide_reports.reason not in ('Child safety','Harassment or threats'));$new$;
begin
  if cardinality(string_to_array(src,old_rule))<>2 then raise exception 'guide report rule changed'; end if;
  execute replace(src,old_rule,new_rule);
end
$patch$;

create function sisi.report_updates() returns jsonb
language plpgsql stable security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  who uuid:=auth.uid();
begin
  if who is null or not sisi.active_member() then raise exception 'sign_in_required'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(item) order by item.created desc,item.kind),'[]'::jsonb)
    from (select kind,reason,created,resolved from reports where reporter=who
      union all select 'room message',reason,created,resolved from walk_reports where reporter=who
      union all select 'guide',reason,created,resolved from guide_reports where reporter=who
      order by created desc,kind limit 40) item);
end $$;
revoke all on function sisi.report_updates() from public,anon,authenticated;
grant execute on function sisi.report_updates() to authenticated;
create function public.sisi_report_updates() returns jsonb
language sql stable security invoker set search_path=pg_catalog,pg_temp as $$
  select sisi.report_updates()
$$;
revoke all on function public.sisi_report_updates() from public,anon,authenticated;
grant execute on function public.sisi_report_updates() to authenticated;

alter table sisi.members add column avatar_queued_at timestamptz;
alter table sisi.posts add column post_queued_at timestamptz;
update sisi.members set avatar_queued_at=now() where pending_avatar is not null;
update sisi.posts set post_queued_at=created where status='pending';

create function sisi.stamp_review() returns trigger
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
begin
  if tg_table_name='members' then
    if tg_op='INSERT' or new.pending_avatar is distinct from old.pending_avatar then
      new.avatar_queued_at:=case when new.pending_avatar is not null then clock_timestamp() end;
    end if;
  else
    if tg_op='INSERT' or new.status is distinct from old.status or new.revision is distinct from old.revision then
      new.post_queued_at:=case when new.status='pending' then clock_timestamp() end;
    end if;
  end if;
  return new;
end $$;
revoke all on function sisi.stamp_review() from public,anon,authenticated;
create trigger queue_avatar before insert or update of pending_avatar on sisi.members
  for each row execute function sisi.stamp_review();
create trigger queue_card before insert or update of status,revision on sisi.posts
  for each row execute function sisi.stamp_review();

create view sisi.review_desk with (security_invoker=true) as
  with items as (
    select q.source,q.kind,q.target,q.revision,q.report_count,q.urgent,
           coalesce(m.avatar_queued_at,p.post_queued_at,q.created) as queued_at
    from sisi.review_queue q
    left join sisi.members m on q.source='submission' and q.kind='profile' and m.id=q.target
    left join sisi.posts p on q.source='submission' and q.kind='post' and p.id=q.target
  )
  select *, queued_at+case when urgent then interval '15 minutes' else interval '12 hours' end as due_at
  from items order by urgent desc,queued_at;
revoke all on sisi.review_desk from public,anon,authenticated;

create function sisi.resolve_guide_report(item uuid,take_down boolean) returns void
language plpgsql security invoker set search_path=pg_catalog,sisi,pg_temp as $$
begin
  if take_down is null then raise exception 'decision_required'; end if;
  perform 1 from city_guides where target=item for update;
  update guide_reports set resolved=clock_timestamp() where target=item and resolved is null;
  if not found then raise exception 'no_pending_report'; end if;
  if take_down then update city_guides set published=false where target=item; end if;
end $$;
revoke all on function sisi.resolve_guide_report(uuid,boolean) from public,anon,authenticated;

create function sisi.review_monitor() returns void
language plpgsql security invoker set search_path=pg_catalog,sisi,pg_temp as $$
declare
  urgent_count int;
  overdue_count int;
begin
  select count(*) filter(where urgent),count(*) filter(where due_at<=now())
    into urgent_count,overdue_count from review_desk;
  if urgent_count>0 or overdue_count>0 then
    raise warning 'Sisi review desk needs attention. Urgent %, overdue %',urgent_count,overdue_count;
  end if;
end $$;
revoke all on function sisi.review_monitor() from public,anon,authenticated;
select cron.schedule('sisi-review-monitor','*/5 * * * *','select sisi.review_monitor()');
notify pgrst,'reload schema';
