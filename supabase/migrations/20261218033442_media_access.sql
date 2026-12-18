-- Enable after deploying walk-media, remove-account and sweep-media. New clients use signed online reads.
begin;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('walks-recovery','walks-recovery',false,25000000,array['image/jpeg','video/mp4'])
on conflict(id) do nothing;
do $$ begin
  if not exists(select from storage.buckets where id='walks-recovery' and not public)
    then raise exception 'archive must be private'; end if;
end $$;
-- Service uploads have no Storage owner_id. Only the authenticated handler sets the account prefix.
create policy "Only validated uploads" on storage.objects as restrictive for insert to authenticated,anon
with check (bucket_id not in ('walks','walks-recovery','sisi-programs'));
create policy "Signed reads only" on storage.objects as restrictive for select to authenticated,anon
using (bucket_id not in ('walks','walks-recovery','sisi-programs'));

do $patch$
declare src text;
begin
  src:=pg_get_functiondef('public.color_wall(text,jsonb)'::regprocedure);
  if position('and owner_id=me::text' in src)=0 then raise exception 'unexpected ownership contract'; end if;
  src:=replace(src,'and owner_id=me::text',
    'and (owner_id=me::text or (nullif(owner_id,'''') is null and split_part(name,''/'',1)=me::text))');
  execute src;
  src:=pg_get_functiondef('sisi.schedule_cleanup()'::regprocedure);
  src:=replace(src,'select o.name,o.owner_id from storage.objects o',
    'select o.name,split_part(o.name,''/'',1) as owner_id from storage.objects o');
  src:=replace(src,'and split_part(o.name,''/'',1)=o.owner_id',
    'and (nullif(o.owner_id,'''') is null or split_part(o.name,''/'',1)=o.owner_id)');
  if position('as owner_id' in src)=0 then raise exception 'unexpected cleanup contract'; end if;
  execute src;
end $patch$;

-- A bounded copy queue for approved and pending linked files only, never served to the app.
create table sisi.archive_jobs(ticket uuid primary key default gen_random_uuid(),
  expires timestamptz not null default now()+interval '2 minutes');
alter table sisi.archive_jobs enable row level security;
revoke all on sisi.archive_jobs from public,anon,authenticated;
create function sisi.archive_tick() returns void language plpgsql set search_path=pg_catalog,sisi,pg_temp as $$
declare code uuid;
begin
  delete from archive_jobs where expires<=now();
  if exists(select from storage.objects o where bucket_id='walks' and referenced(o.name)
       and not exists(select from storage.objects b where b.bucket_id='walks-recovery' and b.name=o.name)) then
    insert into archive_jobs default values returning ticket into code;
    perform net.http_post(url:='https://pwkzbusigaucjgygybro.supabase.co/functions/v1/sweep-media',
      headers:=jsonb_build_object('x-sisi-archive',code),body:='{}'::jsonb,timeout_milliseconds:=50000);
  end if;
  -- Cover a delete which races a copy, but preserve a recovery object when the original is missing.
  insert into media_cleanup(path)
    select b.name from storage.objects b where b.bucket_id='walks-recovery' and not referenced(b.name)
      and b.created_at<now()-interval '10 minutes' limit 100 on conflict do nothing;
end $$;
revoke all on function sisi.archive_tick() from public,anon,authenticated;
create function public.sisi_archive(code uuid) returns jsonb language plpgsql security definer
set search_path=pg_catalog,sisi,pg_temp as $$
begin
  delete from archive_jobs where ticket=code and expires>now();
  if not found then raise exception 'invalid_ticket'; end if;
  return coalesce((select jsonb_agg(q.name) from (
    select o.name from storage.objects o where bucket_id='walks' and referenced(o.name)
      and not exists(select from storage.objects b where b.bucket_id='walks-recovery' and b.name=o.name)
      order by o.created_at limit 20) q),'[]');
end $$;
revoke all on function public.sisi_archive(uuid) from public,anon,authenticated;
grant execute on function public.sisi_archive(uuid) to service_role;
select cron.schedule('sisi-media-recovery','*/10 * * * *','select sisi.archive_tick()');

create function public.sisi_client_signal(subject uuid,topic_name text) returns void language plpgsql security definer
set search_path=pg_catalog,sisi,pg_temp as $$
begin
  if topic_name not in ('signin','store','media','post','messages','crash') then return; end if;
  insert into media_budget as b values(subject,(now() at time zone 'UTC')::date,'signals',0,1)
    on conflict(member,day,direction) do update set requests=b.requests+1 where b.requests<50;
  if found then perform signal(topic_name); end if;
end $$;
revoke all on function public.sisi_client_signal(uuid,text) from public,anon,authenticated;
grant execute on function public.sisi_client_signal(uuid,text) to service_role;
-- Monitor the total volume of signed grants separately from actual provider egress.
create function sisi.budget_watch() returns void language plpgsql
set search_path=pg_catalog,sisi,pg_temp as $$
declare granted bigint; failed int;
begin
  select coalesce(sum(bytes),0) into granted from media_budget
    where day=(now() at time zone 'UTC')::date and direction in ('program','walk');
  if granted>=1000000000 then raise warning 'Sisi: daily media grants reached % bytes',granted; end if;
  select count(*) into failed from erasure where finished is null and started<now()-interval '30 minutes';
  if failed>0 then raise warning 'Sisi: % deletion requests delayed',failed; end if;
  if (select count(*) from auth.users where is_anonymous and created_at>=now()-interval '1 hour')>=100
    then raise warning 'Sisi: high anonymous signup volume'; end if;
  if exists(select from storage.objects b where b.bucket_id='walks-recovery' and referenced(b.name)
      and not exists(select from storage.objects o where o.bucket_id='walks' and o.name=b.name))
    then raise warning 'Sisi: linked original missing, check private recovery bucket'; end if;
end $$;
revoke all on function sisi.budget_watch() from public,anon,authenticated;
select cron.schedule('sisi-budget-watch','7 * * * *','select sisi.budget_watch()');

notify pgrst,'reload schema';
commit;
