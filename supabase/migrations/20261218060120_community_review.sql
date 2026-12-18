-- Keep the existing wall RPC and the text that people actually wrote.
-- The compact text below is only used for comparisons against the private list.
begin;

create function sisi.moderation_key(input_text text) returns text
language sql immutable strict parallel safe security invoker
set search_path = pg_catalog, pg_temp as $$
  select regexp_replace(
    translate(lower(normalize(input_text, NFKC)),
              U&'\00AD\200B\200C\200D\200E\200F\202A\202B\202C\202D\202E\2060\2066\2067\2068\2069\FEFF', ''),
    '[[:space:][:cntrl:]]+', '', 'g')
$$;

create function sisi.check_community_text() returns trigger
language plpgsql security invoker set search_path = pg_catalog, pg_temp as $$
declare
  field_name text;
  item jsonb := to_jsonb(new);
  value_key text;
begin
  foreach field_name in array tg_argv loop
    value_key := sisi.moderation_key(item ->> field_name);
    if value_key = '' and field_name in ('name', 'body', 'hue') then
      raise exception 'empty_text';
    end if;
    if value_key <> '' and exists (
      select from sisi.filtered_terms f
      where strpos(value_key, nullif(sisi.moderation_key(f.term), '')) > 0
    ) then
      raise exception 'filtered';
    end if;
  end loop;
  return new;
end
$$;

revoke all on function sisi.moderation_key(text), sisi.check_community_text()
  from public, anon, authenticated;

-- The wall inserts a generated Walker name on first access. User input only
-- reaches members on name edits. Approval and read-receipt writes stay untouched.
create trigger screen_member_name before update of name on sisi.members
  for each row execute function sisi.check_community_text('name');
create trigger screen_post_text before insert or update of caption, city, hue on sisi.posts
  for each row execute function sisi.check_community_text('caption', 'city', 'hue');
create trigger screen_comment_text before insert or update of body on sisi.comments
  for each row execute function sisi.check_community_text('body');
create trigger screen_letter_text before insert or update of body on sisi.letters
  for each row execute function sisi.check_community_text('body');

-- Operator triage only. No reporter IDs, message bodies or storage URLs.
-- Existing records have no reliable submission timestamp for portraits.
create view sisi.review_queue with (security_invoker = true) as
  select 'report'::text as source, kind, target, null::uuid as revision,
         min(created) as created, count(*) as report_count,
         bool_or(reason in ('Child safety', 'Harassment or threats', 'Harassment')) as urgent
    from sisi.reports where resolved is null group by kind, target
  union all
  select 'submission', 'post', id, revision, created, 0, false
    from sisi.posts where status = 'pending'
  union all
  select 'submission', 'profile', id, null, null, 0, false
    from sisi.members where pending_avatar is not null;

revoke all on sisi.review_queue from public, anon, authenticated;
commit;
