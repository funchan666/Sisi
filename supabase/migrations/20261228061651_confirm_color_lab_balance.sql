do $migration$
declare
  src text := pg_get_functiondef('sisi.coin_book(text,jsonb)'::regprocedure);
  marker constant text := $before$    elsif w.gift+(case when test_mode then w.sandbox else w.balance end)<amount then result:='short';$before$;
  check_balance constant text := $after$
    elsif payload ? 'quoted' and (payload->>'quoted')::bigint is distinct from
      (w.gift + case when test_mode then w.sandbox else w.balance end) then result:='changed';$after$;
begin
  if position(check_balance in src)>0 then return; end if;
  if cardinality(string_to_array(src,marker))<>2 or position('where owner=who for update' in src)=0 then
    raise exception 'unexpected coin_book spend contract';
  end if;
  execute replace(src,marker,marker||check_balance);
end
$migration$;
