begin;
create table sisi.coin_packs(
  sku text primary key, cents int not null, coins int not null check(coins>0),
  launched timestamptz not null default now()
);
insert into sisi.coin_packs(sku,cents,coins) values
  ('mvonpijjjpziojxy',99,500),
  ('lpyfmvvkzuewvemm',199,1050),
  ('rftnqkzpjwbsvxhe',299,1620),
  ('ygwpllefomaegeav',499,2800),
  ('fynulukwomjsaxbv',999,5900),
  ('jtrkeznbudjwexxt',1999,12400),
  ('ukdzgqhvxsrlcwna',2999,19200),
  ('cxclcyrmtkbeyamd',4999,33500),
  ('bfqcrxagwnzezmyy',9999,72000);

create table public.sisi_wallets(
  owner uuid primary key references auth.users(id) on delete cascade,
  balance bigint not null default 0, sandbox bigint not null default 0,
  gift int not null default 0 check(gift between 0 and 360),
  welcome boolean not null default false, revision bigint not null default 1
);
create table sisi.coin_moves(
  ref text primary key, owner uuid not null references public.sisi_wallets on delete cascade,
  kind text not null, delta int not null, test boolean not null default false,
  created timestamptz not null default clock_timestamp()
);
create index coin_history on sisi.coin_moves(owner,created desc);
alter table sisi.coin_packs enable row level security;
alter table sisi.coin_moves enable row level security;
alter table public.sisi_wallets enable row level security;
revoke all on sisi.coin_packs,sisi.coin_moves,public.sisi_wallets from public,anon,authenticated;
grant select on public.sisi_wallets to authenticated;
create policy own_balance on public.sisi_wallets for select to authenticated
  using (owner=(select auth.uid()));
alter publication supabase_realtime add table public.sisi_wallets;

create function sisi.coin_book(action text,payload jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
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
begin
  if action in ('credit','refund') then
    if auth.role() is distinct from 'service_role' then raise exception 'denied'; end if;
    who := (payload->>'owner')::uuid;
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
    if exists(select from coin_moves where ref in (k,'void:'||k) and (owner<>who or kind<>code))
      then raise exception 'wrong_account'; end if;
    if action='refund' then
      amount:=case when exists(select from coin_moves where ref=k) then -amount else 0 end;
      k:='void:'||k;
    elsif exists(select from coin_moves where ref='void:'||k) then raise exception 'refunded'; end if;
    insert into coin_moves(ref,owner,kind,delta,test) values(k,who,code,amount,test_mode) on conflict do nothing;
    if found then
      if test_mode then w.sandbox:=w.sandbox+amount; else w.balance:=w.balance+amount; end if;
      w.revision:=w.revision+1;
      result:='recorded';
    else result:='duplicate'; end if;
  else raise exception 'unsupported';
  end case;
  update public.sisi_wallets set balance=w.balance,sandbox=w.sandbox,gift=w.gift,welcome=w.welcome,revision=w.revision
    where owner=who and revision<w.revision;
  return to_jsonb(w)||jsonb_build_object('result',result,'unlocks',coalesce(
    (select jsonb_agg(split_part(ref,':',3)||':'||kind||':'||split_part(ref,':',5))
      from coin_moves where owner=who and kind in ('neon','trail')),'[]'::jsonb));
end $$;
revoke all on function sisi.coin_book(text,jsonb) from public,anon;
grant usage on schema sisi to service_role;
grant execute on function sisi.coin_book(text,jsonb) to authenticated,service_role;
create function public.sisi_coins(action text,payload jsonb default '{}') returns jsonb
language sql security invoker set search_path='' as $$ select sisi.coin_book($1,$2) $$;
revoke all on function public.sisi_coins(text,jsonb) from public,anon;
grant execute on function public.sisi_coins(text,jsonb) to authenticated,service_role;
notify pgrst,'reload schema';
commit;
