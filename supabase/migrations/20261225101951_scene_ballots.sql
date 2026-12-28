create table sisi.scene_ballots (
  room text not null check (room in ('neon','bloom','cafe')),
  round_id bigint not null,
  member uuid not null references sisi.members(id) on delete cascade,
  choice smallint not null check (choice between 0 and 2),
  primary key (room,round_id,member)
);
alter table sisi.scene_ballots enable row level security;
revoke all on sisi.scene_ballots from public,anon,authenticated;
create index scene_ballots_expiry on sisi.scene_ballots(round_id);

create function sisi.party_room(action text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  viewer uuid := auth.uid();
  channel text := payload->>'room';
  snapshot jsonb;
  epoch_time numeric;
  turn bigint;
  voting boolean;
  tally jsonb;
begin
  if viewer is null then raise exception 'sign_in_required'; end if;
  snapshot := sisi.live_walk(case when action='vote' then 'sync' else action end, payload);
  if action not in ('vote','join','send','sync') then return snapshot; end if;
  epoch_time := (snapshot->>'now')::numeric;
  turn := floor(epoch_time / 60)::bigint;
  voting := epoch_time < turn * 60 + 45;
  if action='vote' then
    if payload->>'choice' is null or payload->>'choice' not in ('0','1','2') then raise exception 'invalid_choice'; end if;
    if voting and (payload->>'round') = turn::text then
      insert into sisi.scene_ballots(room,round_id,member,choice)
      values(channel,turn,viewer,(payload->>'choice')::smallint)
      on conflict (room,round_id,member) do nothing;
    end if;
  end if;
  select jsonb_build_object('id',turn, 'open',voting, 'choice',max(b.choice) filter(where b.member=viewer),
    'votes',jsonb_build_array(count(*) filter(where b.choice=0), count(*) filter(where b.choice=1), count(*) filter(where b.choice=2)))
    into tally
    from sisi.scene_ballots b
    where b.round_id=turn and b.room=channel and not sisi.blocked(viewer,b.member);
  return snapshot || jsonb_build_object('round',tally);
end $$;
revoke all on function sisi.party_room(text,jsonb) from public,anon,authenticated;
grant execute on function sisi.party_room(text,jsonb) to authenticated;

create function public.sisi_party_room(action text,payload jsonb) returns jsonb
language sql security invoker set search_path = '' as $$ select sisi.party_room(action,payload) $$;
revoke all on function public.sisi_party_room(text,jsonb) from public,anon,authenticated;
grant execute on function public.sisi_party_room(text,jsonb) to authenticated;

select cron.schedule('sisi-scene-ballot-expiry','*/5 * * * *',$purge$
  delete from sisi.scene_ballots where round_id<floor(extract(epoch from now())/60)::bigint;
$purge$);
notify pgrst, 'reload schema';
