create or replace function sisi.active_member() returns boolean
language sql stable security definer set search_path=pg_catalog,sisi,pg_temp as $$
  select exists(
    select from auth.users u where u.id=auth.uid()
      and (u.banned_until is null or u.banned_until<=statement_timestamp())
  ) and not exists(select from sisi.erasure e where e.member=auth.uid())
$$;

create or replace function sisi.blocked(a uuid,b uuid) returns boolean
language sql stable security invoker set search_path=pg_catalog,sisi,pg_temp as $$
  select exists(select from sisi.edges where kind='block'
                and ((owner=a and peer=b) or (owner=b and peer=a)))
      or sisi.hidden(a,'profile',b) or sisi.hidden(b,'profile',a)
      or exists(select from auth.users u where u.id in (a,b) and u.banned_until>statement_timestamp())
$$;

do $patch$
declare
  src text;
  prior text;
  revised text;
begin
  src:=pg_get_functiondef('public.color_wall(text,jsonb)'::regprocedure);
  prior:=$before$insert into reports(reporter,kind,target,reason) values(me,kind_arg,other,payload->>'reason') on conflict do nothing;$before$;
  revised:=$after$insert into reports(reporter,kind,target,reason) values(me,kind_arg,other,payload->>'reason')
    on conflict(reporter,kind,target) do update
      set reason=excluded.reason, resolved=null,
          created=case when reports.resolved is null then reports.created else now() end
      where reports.resolved is not null or
        (excluded.reason in ('Child safety','Harassment or threats') and
         reports.reason not in ('Child safety','Harassment or threats','Harassment'));$after$;
  if cardinality(string_to_array(src,prior))<>2 then raise exception 'unexpected wall report contract'; end if;
  execute replace(src,prior,revised);

  src:=pg_get_functiondef('sisi.walk_dispatch(text,jsonb)'::regprocedure);
  prior:=$before$insert into walk_reports(reporter,target,reason) values(me,event_id,reason_text) on conflict do nothing;$before$;
  revised:=$after$insert into walk_reports(reporter,target,reason) values(me,event_id,reason_text)
      on conflict(reporter,target) do update
        set reason=excluded.reason, resolved=null,
            created=case when walk_reports.resolved is null then walk_reports.created else now() end
        where walk_reports.resolved is not null or
          (excluded.reason in ('Child safety','Harassment or threats') and
           walk_reports.reason not in ('Child safety','Harassment or threats'));$after$;
  if cardinality(string_to_array(src,prior))<>2 then raise exception 'unexpected room report contract'; end if;
  execute replace(src,prior,revised);
end
$patch$;
