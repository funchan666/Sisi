-- Only for Sisi. Objects are deleted through the storage service, never by changing storage.objects.
begin;
create extension if not exists pg_cron;
create extension if not exists pg_net;
create table sisi.cleanup_invocations (
  token uuid primary key default gen_random_uuid(),
  expires timestamptz not null default now()+interval '2 minutes'
);
alter table sisi.cleanup_invocations enable row level security;
revoke all on table sisi.cleanup_invocations from public,anon,authenticated;
alter table sisi.media_cleanup add column batch uuid;
alter table sisi.media_cleanup add column leased_until timestamptz;

create function sisi.available_path(object_key text) returns boolean
language sql stable security definer set search_path=pg_catalog,sisi,pg_temp as $$
  select split_part(object_key,'/',1)=auth.uid()::text
    and not exists(select from media_cleanup where path=object_key)
$$;
revoke all on function sisi.available_path(text) from public,anon;
grant execute on function sisi.available_path(text) to authenticated;
create policy "Retired paths stay locked" on storage.objects as restrictive for insert to authenticated
  with check (bucket_id <> 'walks' or sisi.available_path(name));

create function sisi.referenced(object_key text) returns boolean language sql stable
set search_path=pg_catalog,sisi,pg_temp as $$
  select exists(select from posts where object_key=any(photos) or video=object_key)
    or exists(select from members where avatar=object_key or pending_avatar=object_key)
$$;

-- Serialise abandoned-object detection with submission for the same owner.
create function sisi.schedule_cleanup() returns void language plpgsql
set search_path=pg_catalog,sisi,pg_temp as $$
declare
  entry record;
  ticket uuid;
begin
  delete from cleanup_invocations where expires<=now();
  for entry in
    select o.name,o.owner_id from storage.objects o
     where o.bucket_id='walks' and o.created_at<now()-interval '48 hours'
       and split_part(o.name,'/',1)=o.owner_id
       and not exists(select from media_cleanup where path=o.name)
       and not referenced(o.name)
     order by o.created_at limit 100
  loop
    if pg_try_advisory_xact_lock(hashtextextended(entry.owner_id,1)) and not referenced(entry.name) then
      insert into media_cleanup(path) values(entry.name) on conflict do nothing;
    end if;
  end loop;
  if exists(select from media_cleanup where leased_until is null or leased_until<now()) then
    insert into cleanup_invocations default values returning token into ticket;
    perform net.http_post(
      url:='https://pwkzbusigaucjgygybro.supabase.co/functions/v1/sweep-media',
      body:='{}'::jsonb,headers:=jsonb_build_object('x-sisi-ticket',ticket),
      timeout_milliseconds:=45000
    );
  end if;
end $$;
revoke all on function sisi.schedule_cleanup(),sisi.referenced(text) from public,anon,authenticated;

-- Only the edge worker can consume a single-use ticket. No deletion paths come from the caller.
create function public.sisi_cleanup_batch(ticket uuid, finish boolean default false)
returns jsonb language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  files jsonb;
begin
  if finish then
    delete from media_cleanup where batch=ticket;
    return '[]'::jsonb;
  end if;
  delete from cleanup_invocations where token=ticket and expires>now();
  if not found then raise exception 'invalid_ticket'; end if;
  delete from media_cleanup c where referenced(c.path);
  with picked as (
    select path from media_cleanup where leased_until is null or leased_until<now()
    order by queued limit 100 for update skip locked
  ), leased as (
    update media_cleanup m set batch=ticket,leased_until=now()+interval '10 minutes'
    from picked p where m.path=p.path returning m.path
  ) select jsonb_agg(path) into files from leased;
  return coalesce(files,'[]');
end $$;
revoke all on function public.sisi_cleanup_batch(uuid,boolean) from public,anon,authenticated;
grant execute on function public.sisi_cleanup_batch(uuid,boolean) to service_role;
select cron.schedule('sisi-media-retention','9,39 * * * *','select sisi.schedule_cleanup()');
commit;
