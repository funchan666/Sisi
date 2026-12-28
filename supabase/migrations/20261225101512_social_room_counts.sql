create function sisi.room_counts() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  viewer uuid := auth.uid();
  rooms jsonb;
begin
  if viewer is null or not sisi.active_member() then raise exception 'sign_in_required'; end if;
  select jsonb_object_agg(room_key, people) into rooms
  from (
    select channel.room_key, count(a.member) as people
    from (values ('neon'), ('bloom'), ('cafe')) as channel(room_key)
    left join sisi.walk_audience a on a.room=channel.room_key
      and a.touched > statement_timestamp() - interval '22 seconds'
      and a.member<>viewer
      and not sisi.blocked(viewer,a.member)
    group by channel.room_key
  ) totals;
  return rooms;
end $$;

revoke all on function sisi.room_counts() from public, anon, authenticated;
grant execute on function sisi.room_counts() to authenticated;

create function public.sisi_room_counts() returns jsonb
language sql stable security invoker set search_path = '' as $$ select sisi.room_counts() $$;
revoke all on function public.sisi_room_counts() from public, anon, authenticated;
grant execute on function public.sisi_room_counts() to authenticated;
notify pgrst, 'reload schema';
