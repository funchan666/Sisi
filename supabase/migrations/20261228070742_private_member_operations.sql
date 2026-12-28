do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public,anon,authenticated;
  end if;
end $$;

alter function public.color_wall(text,jsonb) set schema sisi;
alter function public.sisi_history(boolean,timestamptz,text) set schema sisi;
alter function public.sisi_thread(uuid,uuid[],timestamptz,uuid,uuid[]) set schema sisi;

create function public.color_wall(action text,payload jsonb default '{}'::jsonb)
returns jsonb language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select sisi.color_wall($1,$2)
$$;

create function public.sisi_history(test_mode boolean,before_at timestamptz default null,before_ref text default null)
returns jsonb language sql stable security invoker set search_path=pg_catalog,pg_temp as $$
  select sisi.sisi_history($1,$2,$3)
$$;

create function public.sisi_thread(peer uuid,known uuid[] default '{}'::uuid[],
  before_at timestamptz default null,before_id uuid default null,seen_ids uuid[] default null)
returns jsonb language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select sisi.sisi_thread($1,$2,$3,$4,$5)
$$;

revoke all on function public.color_wall(text,jsonb),
  public.sisi_history(boolean,timestamptz,text),
  public.sisi_thread(uuid,uuid[],timestamptz,uuid,uuid[]) from public,anon,authenticated,service_role;
grant execute on function public.color_wall(text,jsonb),
  public.sisi_history(boolean,timestamptz,text),
  public.sisi_thread(uuid,uuid[],timestamptz,uuid,uuid[]) to authenticated;

notify pgrst,'reload schema';
