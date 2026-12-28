create table sisi.apple_states(
  ref text primary key,
  owner uuid not null references public.sisi_wallets(owner) on delete cascade,
  sku text not null references sisi.coin_packs(sku),
  signed_at bigint not null check(signed_at>=0),
  refunded boolean not null
);
alter table sisi.apple_states enable row level security;
revoke all on sisi.apple_states from public,anon,authenticated;
create index apple_states_refunds on sisi.apple_states(owner) where refunded;

lock table sisi.coin_moves in share row exclusive mode;
insert into sisi.apple_states(ref,owner,sku,signed_at,refunded)
select substring(ref from 'apple:.*$'),owner,kind,
       coalesce(max((extract(epoch from created)*1000)::bigint) filter(where ref like 'void:%' or ref like 'restore:%'),0),
       bool_or(ref like 'void:%') and not bool_or(ref like 'restore:%')
from sisi.coin_moves where ref ~ '^(void:|restore:)?apple:(true|false):[0-9]+$'
group by 1,2,3;

CREATE OR REPLACE FUNCTION sisi.coin_book(action text, payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'sisi', 'pg_temp'
AS $function$
declare
  who uuid := auth.uid();
  w public.sisi_wallets;
  initial int;
  code text := payload->>'code';
  test_mode boolean := coalesce((payload->>'sandbox')::boolean,false);
  k text;
  amount int;
  result text := 'ok';
  bonus int;
  previous sisi.apple_states%rowtype;
  stamp bigint;
  is_refund boolean;
  entry text;
begin
  if auth.uid() is not null then
    perform pg_advisory_xact_lock_shared(hashtextextended(auth.uid()::text,9));
    if not sisi.active_member() then raise exception 'sign_in_required'; end if;
  end if;
  if action in ('credit','refund') then
    if auth.role() is distinct from 'service_role' then raise exception 'denied'; end if;

    who := (payload->>'owner')::uuid;
    perform pg_advisory_xact_lock_shared(hashtextextended(who::text,9));
    if exists(select from erasure where member=who) or not exists(select from auth.users where id=who) then
      return '{"result":"closed"}'::jsonb;
    end if;
  end if;
  select case when u.created_at >= (select min(launched) from coin_packs) then 360 else 0 end
    into strict initial from auth.users u where u.id=who;
  insert into public.sisi_wallets(owner,gift,welcome) values(who,initial,initial>0) on conflict do nothing;
  if found and initial>0 then
    insert into coin_moves(ref,owner,kind,delta) values('gift:'||who,who,'welcome',initial);
  end if;
  select * into strict w from public.sisi_wallets where owner=who for update;
  case action
  when 'read' then null;
  when 'seen' then
    if w.welcome then w.welcome:=false; w.revision:=w.revision+1; end if;
  when 'quote' then
    if not exists(select from coin_packs p where p.sku=code and p.coins=(payload->>'coins')::int
        and p.cents=(payload->>'cents')::int) then raise exception 'invalid_pack'; end if;
  when 'spend' then
    amount := case code when 'neon' then 120 when 'trail' then 240 end;
    if amount is null or amount is distinct from (payload->>'cost')::int then raise exception 'invalid_cost'; end if;
    k := 'use:'||who||':'||test_mode||':'||code||':'||(payload->>'card')::uuid;
    if exists(select from coin_moves where ref=k and owner=who) then result:='owned';
    elsif w.gift+(case when test_mode then w.sandbox else w.balance end)<amount then result:='short';
    elsif payload ? 'quoted' and (payload->>'quoted')::bigint is distinct from
      (w.gift + case when test_mode then w.sandbox else w.balance end) then result:='changed';
    else
      insert into coin_moves(ref,owner,kind,delta,test) values(k,who,code,-amount,test_mode);
      bonus:=least(amount,w.gift);
      w.gift:=w.gift-bonus;
      if test_mode then w.sandbox:=w.sandbox-amount+bonus; else w.balance:=w.balance-amount+bonus; end if;
      w.revision:=w.revision+1;
      result:='spent';
    end if;
  when 'credit','refund' then
    if coalesce(payload->>'id','') !~ '^[0-9]{1,40}$' then raise exception 'invalid_transaction'; end if;
    select coins into strict amount from coin_packs where sku=code;
    k:='apple:'||test_mode||':'||(payload->>'id');
    is_refund := action='refund';
    stamp := (payload->>'signed_at')::bigint;
    if stamp is null then
      stamp:=case when is_refund then (extract(epoch from clock_timestamp())*1000)::bigint else 0 end;
    end if;
    if stamp<0 or stamp>(extract(epoch from clock_timestamp())*1000)::bigint+120000 then
      raise exception 'invalid_signed_date';
    end if;
    select * into previous from apple_states where ref=k for update;
    if found and (previous.owner<>who or previous.sku<>code) then raise exception 'wrong_account'; end if;
    if previous.ref is not null and (stamp<previous.signed_at or
          (stamp=previous.signed_at and (previous.refunded or not is_refund))) then
      result:=case when previous.refunded and not is_refund then 'refunded' else 'duplicate' end;
    else
      insert into apple_states(ref,owner,sku,signed_at,refunded) values(k,who,code,stamp,is_refund)
        on conflict(ref) do update set signed_at=excluded.signed_at,refunded=excluded.refunded
        where apple_states.owner=excluded.owner and apple_states.sku=excluded.sku;
      if not found then raise exception 'wrong_account'; end if;
      if previous.refunded is not distinct from is_refund then
        result:='duplicate';
      else
        if is_refund then
          amount:=case when previous.ref is null then 0 else -amount end;
          entry:='void:'||stamp||':'||k;
        elsif previous.refunded then
          entry:='restore:'||stamp||':'||k;
        else
          entry:=k;
        end if;
        insert into coin_moves(ref,owner,kind,delta,test) values(entry,who,code,amount,test_mode);
        if test_mode then w.sandbox:=w.sandbox+amount; else w.balance:=w.balance+amount; end if;
        w.revision:=w.revision+1;
        result:='recorded';
      end if;
    end if;
  else raise exception 'unsupported';
  end case;
  update public.sisi_wallets set balance=w.balance,sandbox=w.sandbox,gift=w.gift,welcome=w.welcome,revision=w.revision
    where owner=who and revision<w.revision;
  return to_jsonb(w)||jsonb_build_object('result',result,
    'refunds',coalesce((select jsonb_agg(ref) from apple_states where owner=who and refunded),'[]'::jsonb),
    'unlocks',coalesce(
    (select jsonb_agg(split_part(ref,':',3)||':'||kind||':'||split_part(ref,':',5))
      from coin_moves where owner=who and kind in ('neon','trail')),'[]'::jsonb));
end $function$
;
