begin;
create function sisi.my_profile() returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare
  me uuid := auth.uid();
  profile jsonb;
begin
  if me is null then raise exception 'sign_in_required'; end if;
  perform pg_advisory_xact_lock_shared(hashtextextended(me::text,9));
  if not sisi.active_member() then raise exception 'sign_in_required'; end if;

  select jsonb_build_object('id',m.id,'name',m.name,'avatar',m.avatar,
    'pendingAvatar',case when m.pending_avatar like me::text||'/portrait/%' then m.pending_avatar end,
    'blocked',false,'following',false,'follows',false)
    into profile from sisi.members m where m.id=me;

  if not found then
    return public.color_wall('person',jsonb_build_object('id',me));
  end if;
  return profile;
end $$;
revoke all on function sisi.my_profile() from public,anon,authenticated;
grant execute on function sisi.my_profile() to authenticated;

create function public.sisi_my_profile() returns jsonb
language sql security invoker set search_path = '' as $$ select sisi.my_profile() $$;
revoke all on function public.sisi_my_profile() from public,anon,authenticated;
grant execute on function public.sisi_my_profile() to authenticated;
notify pgrst,'reload schema';
commit;
