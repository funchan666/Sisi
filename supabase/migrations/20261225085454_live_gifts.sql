alter function sisi.live_walk(text,jsonb) rename to walk_dispatch;
revoke all on function sisi.walk_dispatch(text,jsonb) from public,anon,authenticated;
create function sisi.live_walk(action text,payload jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  me uuid:=auth.uid();
  effect text:=payload->>'body';
  price integer;
  current_amount integer;
  bonus integer;
  test_mode boolean;
  entry_key text;
  ledger jsonb;
  audience jsonb;
  outcome text;
begin
  if action is distinct from 'send' or payload->>'kind' is distinct from 'gift' or effect='camera' then
    return sisi.walk_dispatch(action,payload);
  end if;
  if me is null or pg_column_size(payload)>2048 then raise exception 'invalid_request'; end if;
  perform pg_advisory_xact_lock_shared(hashtextextended(me::text,9));
  if not active_member() then raise exception 'sign_in_required'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text,47));
  price:=case effect when 'postcard' then 20 when 'trophy' then 60 end;
  test_mode:=(payload->>'sandbox')::boolean;
  entry_key:='live:'||me||':'||(payload->>'id')::uuid;
  if price is null or price is distinct from (payload->>'cost')::integer or test_mode is null or entry_key is null
    or payload->>'room' is null or payload->>'quoted' is null then raise exception 'invalid_cost'; end if;
  if not exists(select from walk_audience where member=me and visit=(payload->>'visit')::uuid
    and room=payload->>'room' and touched>clock_timestamp()-interval '22 seconds') then raise exception 'rejoin_room'; end if;
  ledger:=sisi.coin_book('read','{}');
  current_amount:=(ledger->>'gift')::integer + (case when test_mode then ledger->>'sandbox' else ledger->>'balance' end)::integer;
  if exists(select from coin_moves where ref=entry_key) then
    if not exists(select from coin_moves where ref=entry_key and owner=me and test=test_mode and kind='live_'||effect)
      then raise exception 'invalid_event'; end if;
    outcome:='duplicate';
  elsif current_amount<price then outcome:='short';
  elsif current_amount<>(payload->>'quoted')::integer then outcome:='changed';
  else
    if exists(select from walk_events where id=(payload->>'id')::uuid) then raise exception 'invalid_event'; end if;
    audience:=sisi.walk_dispatch(action,payload);
    insert into coin_moves(ref,owner,kind,delta,test) values(entry_key,me,'live_'||effect,-price,test_mode);
    bonus:=least(price,(ledger->>'gift')::integer);
    update public.sisi_wallets set gift=gift-bonus,
      balance=balance-case when test_mode then 0 else price-bonus end,
      sandbox=sandbox-case when test_mode then price-bonus else 0 end,revision=revision+1 where owner=me;
    ledger:=sisi.coin_book('read','{}');
    outcome:='sent';
  end if;
  return coalesce(audience,sisi.walk_dispatch('sync',payload)) ||
    jsonb_build_object('wallet',ledger||jsonb_build_object('result',outcome));
end $$;
revoke all on function sisi.live_walk(text,jsonb) from public,anon,authenticated;
grant execute on function sisi.live_walk(text,jsonb) to authenticated;
create or replace function public.sisi_live_walk(action text,payload jsonb) returns jsonb
language sql security invoker set search_path='' as $$ select sisi.live_walk($1,$2) $$;
revoke all on function public.sisi_live_walk(text,jsonb) from public,anon,authenticated;
grant execute on function public.sisi_live_walk(text,jsonb) to authenticated;
notify pgrst,'reload schema';
