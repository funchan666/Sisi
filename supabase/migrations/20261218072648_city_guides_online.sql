begin;
set local lock_timeout = '5s';

create table sisi.city_guides (
  id text primary key check (id ~ '^[a-z0-9-]{1,48}$'),
  target uuid not null unique default gen_random_uuid(),
  position_no smallint not null unique,
  name text not null, city text not null,
  room text not null check (room in ('blue-hour','market-light','vinyl-club','rain-letters')),
  portrait text not null check (portrait ~ '^[a-z0-9-]+[.]jpg$'),
  focus numeric not null check (focus between 0 and 1),
  credit text not null, story text not null,
  color_photo text not null check (color_photo ~ '^[a-z0-9-]+[.]jpg$'),
  color_title text not null, rgb integer not null check (rgb between 0 and 16777215),
  color_author text not null,
  clues text not null, framing text not null, light text not null,
  published boolean not null default true
);
create table sisi.guide_state (
  owner uuid references sisi.members(id) on delete cascade,
  guide text references sisi.city_guides(id) on delete cascade,
  relation text not null check (relation in ('follow','block','none')),
  primary key(owner,guide)
);
create index guide_state_by_guide on sisi.guide_state(guide);
create table sisi.guide_reports (
  reporter uuid references sisi.members(id) on delete cascade,
  target uuid references sisi.city_guides(target),
  reason text not null check (reason in ('Privacy or location','Harassment or threats','Hate or discrimination',
    'Child safety','Sexual content','Impersonation','Stolen work','Spam','Other unsafe content')),
  created timestamptz not null default now(), resolved timestamptz,
  primary key(reporter,target)
);
create index guide_reports_target on sisi.guide_reports(target);
create index guide_reports_pending on sisi.guide_reports(created) where resolved is null;
alter table sisi.city_guides enable row level security;
alter table sisi.guide_state enable row level security;
alter table sisi.guide_reports enable row level security;
revoke all on sisi.city_guides,sisi.guide_state,sisi.guide_reports from public,anon,authenticated;

insert into sisi.city_guides
(id,position_no,name,city,room,portrait,focus,credit,story,color_photo,color_title,rgb,color_author,clues,framing,light)
values
  ('rin',1,'Rin','Osaka','blue-hour','blue-bokeh.jpg',0.24,'Jobert Enamno','I take the long way home past the aquarium. The whole block turns mint when the lights come on.','mist-halo.jpg','Mint halo',10413797,'Yusuke Furuya','Look for mint in a window, a tiled wall and a reflection.','I put the edge of the window through the middle of the frame. It gives me one real street and one reflected street.','Try the last few minutes of blue sky. Tap the mint glow and lower the exposure until the color comes back.'),
  ('micah',2,'Micah','Chicago','blue-hour','sofa-wave.jpg',0.32,'ANTONI SHKRABA production','I keep a folder of blurry pictures from the train. My favorite one is just a purple streak.','purple-crossing.jpg','Violet alley',10367737,'Nguyễn Du','Catch violet in a sign, a shadow and something moving.','I keep one sharp line, like a window frame, in the corner. It makes the blur outside feel like speed.','I wait for a stretch of shadow between two bright signs. That dark gap gives the purple streak somewhere to end.'),
  ('zola',3,'Zola','London','blue-hour','neon-camera.jpg',0.22,'PNW Production','My first camera had a light leak. I still put the brightest shop sign just outside the frame.','neon-jade.jpg','Jade signs',845501,'Alex Knight','Find a green glow on glass, metal and pavement.','Hide the sign just beyond the edge of the frame. I like leaving the green streak on the pavement as the only clue.','Try a shop window from the side. Walk a few steps along the glass and watch where the green gets strongest.'),
  ('bea',4,'Bea','Lisbon','blue-hour','street-camera.jpg',0.32,'Matheus Bertelli','I photograph old cafés at closing time. A single bulb can make the whole counter look like honey.','counter-lamp.jpg','Counter light',14785088,'An Vuong','Frame amber in a doorway, a lampshade and a wooden chair.','I shoot through the doorway and keep a little of the dark doorframe. It makes a narrow counter feel deeper.','I wait for the street to turn blue. The café lamps look warmer against it without any extra editing.'),
  ('lan',5,'Lan','Taipei','market-light','choosing-citrus.jpg',0.12,'Greta Hoffman','I peel fruit in one long spiral. My camera roll is full of the curls I leave on the kitchen table.','lemon-row.jpg','Lemon row',14866040,'Ravi Kant','Find lemon yellow in a fruit, a price tag and a shop awning.','I get close enough to see the pores in the peel, then follow the curve all the way to a corner.','Try a table beside a window. Turn the fruit until the peel casts a thin, curved shadow.'),
  ('dani',6,'Dani','Montréal','market-light','orange-counter.jpg',0.4,'Kampus Production','My apron has a pocket just big enough for a film camera. I get one shot before the first customer.','grape-row.jpg','Grapevine',9226584,'Wellington Fernandes','Look for fresh green in a crate, a bunch of leaves and a painted door.','I line up the slats of a crate with the edge of the photo. A single bunch of grapes breaking that line is enough.','Try the edge of a market awning. I turn the crate toward the open sky until each grape catches a small highlight.'),
  ('alma',7,'Alma','Valencia','market-light','orange-stall.jpg',0.35,'Hakim LEVEL','I shop with a red canvas bag. On Sundays I try to match it to something at every stall.','ruby-fruit.jpg','Ruby fruit',13121312,'Leon Li','Collect ruby red on a label, a piece of fruit and a fabric bag.','I look for two small patches of red at opposite corners. A bag and a price tag can pull the whole shot together.','Direct sun can wash the detail out of red fruit. I step under a stall canopy and tap the brightest berry.'),
  ('vera',8,'Vera','Helsinki','market-light','living-room.jpg',0.38,'Artem Podrez','I buy the crooked flowers nobody takes home. They cast much better shadows on my windowsill.','pale-flower.jpg','Peach petals',16441780,'Niki Inclan','Look for soft peach in petals, wrapping paper and a sunlit wall.','I leave more space on the side the flower leans toward. A bent stem makes a lovely diagonal.','For a crisp shadow, move the flower close to a sunny wall. Pull it away for a softer outline.'),
  ('jules',9,'Jules','Vancouver','vinyl-club','guitar-at-home.jpg',0.52,'Artem Podrez','Most of my songs start as voice notes on the bus. I take a picture at each stop to remember the tune.','forest-deck.jpg','Bottle green',2903625,'Sena Yıldırım','Find deep green on a bench, a street sign and a shaded tree.','I use the same corner of the bus window in every shot. Later the edges line up like frames in a film.','I wait until the bus stops in shade. The deep greens outside show up more clearly when the glass has less glare.'),
  ('nia',10,'Nia','Bristol','vinyl-club','record-crates.jpg',0.32,'Zaquia Kadra','I let the sleeve pick the record. That’s how I ended up with three albums of trumpet solos.','red-record.jpg','Red vinyl',13371673,'Szymon Shields','Shoot a red circle, a red stripe and a single red letter.','I frame a red circle so it almost touches two sides of the photo. Then I try a second shot with half the circle missing.','A record sleeve picks up every overhead light. I tilt it toward the window just until the white glare disappears.'),
  ('mara',11,'Mara','Madrid','vinyl-club','window-guitar-14s.jpg',0.29,'ArtHouse Studio','There’s a yellow chair by the window where I practice. It sneaks into nearly every photo of my guitar.','vinyl-label.jpg','Golden label',16634947,'Stas Knop','Find a golden seat, a round sticker and a splash of sunlight.','I put the chair low in the frame and leave room for its shadow. Sometimes the shadow is my favorite part.','Late afternoon light stretches across the seat. I meter on the yellow patch so the wood grain stays visible.'),
  ('etta',12,'Etta','Atlanta','vinyl-club','stage-rose.jpg',0.4,'Yan Krukau','I save a frame for the empty stage after a show. The last light to go out is always violet.','violet-string.jpg','Purple haze',7497109,'Andrea Román','Look for dusty violet on a poster, a curtain and a quiet corner.','I let the curtain take up one side. A coil of cable on the empty floor tells the rest of the story.','I tap the violet pool of light and darken the shot a little. The shadows can go completely black.'),
  ('mai',13,'Mai','Sapporo','rain-letters','rain-cup.jpg',0.3,'Ron Lach','My umbrella is clear so I can watch the leaves collect on top. October makes the best pictures.','falling-maple.jpg','Maple leaf',13470240,'Ioana Motoc','Spot maple orange in a leaf, a puddle and a weathered railing.','I look straight up through the umbrella. Its ribs draw your eye to a single leaf.','When the sky is bright, I tap the leaf and lift the exposure a touch until its veins show.'),
  ('theo',14,'Theo','Manchester','rain-letters','late-night-mic.jpg',0.37,'cottonbro studio','I record the rain from different bus shelters. The one with the blue roof sounds like a snare drum.','sign-blue.jpg','Rainy blue',5344192,'Andrey Grushnikov','Find rainy blue above you, at eye level and underfoot.','I line up the roof of the shelter with a blue strip on a building across the road. It looks like one long line.','Try a cloudy afternoon. I turn away from bright gaps in the sky so the wet blue paint keeps its color.'),
  ('ada',15,'Ada','Dublin','rain-letters','studio-conversation.jpg',0.36,'George Milton','I read poems into a little recorder. Between takes I photograph whatever is on the café table.','plum-coffee.jpg','Plum cloth',7152695,'Esra Afşar','Look for plum in a book cover, a napkin and a shopfront.','I crop the table down to the corner of a book, a fold in a napkin and the rim of a cup.','I sit beside the window and put the cup on the far side of the book. Its soft shadow deepens the plum color.'),
  ('inez',16,'Inez','Boston','rain-letters','coffee-for-two.jpg',0.55,'Tim Douglas','My best friend and I meet at the same red table every Friday. We’ve got a year of photos from that one seat.','rainy-signal.jpg','Red signal',14235420,'Zeeshaan Shabbir','Catch red on a café table, a shop sign and a light reflected in glass.','I keep the curve of the red table in the bottom of each photo. The changing street above it tells me the season.','Right after rain, I face the window at an angle. The red signs outside start to overlap with the table inside.');

create or replace view sisi.review_queue with (security_invoker = true) as
  select 'report'::text as source, kind, target, null::uuid as revision,
         min(created) as created, count(*) as report_count,
         bool_or(reason in ('Child safety', 'Harassment or threats', 'Harassment')) as urgent
    from sisi.reports where resolved is null group by kind, target
  union all
  select 'submission', 'post', id, revision, created, 0, false
    from sisi.posts where status = 'pending'
  union all
  select 'submission', 'profile', id, null, null, 0, false
    from sisi.members where pending_avatar is not null
  union all
  select 'report','guide',target,null,min(created),count(*),
         bool_or(reason in ('Child safety','Harassment or threats'))
    from sisi.guide_reports where resolved is null group by target;
revoke all on sisi.review_queue from public,anon,authenticated;

create function sisi.guides(action text, payload jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,sisi,pg_temp as $$
declare
  me uuid := auth.uid();
  slug text := payload->>'id';
  entry sisi.city_guides%rowtype;
  current_state text;
  result jsonb;
begin
  if me is null then raise exception 'sign_in_required'; end if;
  perform pg_advisory_xact_lock_shared(hashtextextended(me::text,9));
  if not sisi.active_member() then raise exception 'sign_in_required'; end if;
  if action is null or jsonb_typeof(payload) is distinct from 'object' or pg_column_size(payload)>16384
    then raise exception 'invalid_request'; end if;
  if action in ('follow','unfollow','block','unblock','report') or payload ? 'legacy' then
    perform pg_advisory_xact_lock(hashtextextended(me::text,19));
    insert into sisi.members(id,name) values(me,'Walker '||left(me::text,6)) on conflict do nothing;
  end if;
  if payload ? 'legacy' then
    if jsonb_typeof(payload#>'{legacy,blocked}') is distinct from 'array'
      or jsonb_typeof(payload#>'{legacy,followed}') is distinct from 'array'
      then raise exception 'invalid_request'; end if;
    insert into sisi.guide_state(owner,guide,relation)
      select me,g.id,case when (payload#>'{legacy,blocked}') ? g.id then 'block' else 'follow' end
      from sisi.city_guides g where (payload#>'{legacy,blocked}') ? g.id or (payload#>'{legacy,followed}') ? g.id
      on conflict(owner,guide) do nothing;
  end if;
  if action in ('browse','following','blocked') then
    select jsonb_agg(case when action='blocked' then jsonb_build_object('id',g.id,'name',g.name,'city',g.city)
      else jsonb_build_object('id',g.id,'name',g.name,'city',g.city,'room',g.room,'portrait',g.portrait,'focus',g.focus)
      end order by g.position_no) into result
      from sisi.city_guides g left join sisi.guide_state s on s.owner=me and s.guide=g.id
      where case action
        when 'blocked' then s.relation='block'
        when 'following' then g.published and s.relation='follow'
        else g.published and s.relation is distinct from 'block' end;
    return coalesce(result,'[]'::jsonb);
  end if;
  select g.* into entry from sisi.city_guides g where g.id=slug and (g.published or action='unblock');
  if not found then raise exception 'unavailable'; end if;
  select s.relation into current_state from sisi.guide_state s where s.owner=me and s.guide=slug;
  if current_state='block' and action not in ('block','report','unblock') then raise exception 'unavailable'; end if;
  case action
    when 'profile' then
      return jsonb_build_object('guide',jsonb_build_object('id',entry.id,'name',entry.name,'city',entry.city,
                'room',entry.room,'portrait',entry.portrait,'focus',entry.focus),
        'story',entry.story,'credit',entry.credit,'colorPhoto',entry.color_photo,'colorTitle',entry.color_title,
        'rgb',entry.rgb,'colorAuthor',entry.color_author,'clues',entry.clues,'following',coalesce(current_state='follow',false));
    when 'questions' then
      return jsonb_build_array(jsonb_build_object('id','subject','title','What should I photograph?'),
        jsonb_build_object('id','framing','title','How would you frame it?'),
        jsonb_build_object('id','light','title','What light works best?'));
    when 'answer' then
      case payload->>'question'
        when 'subject' then return jsonb_build_object('text',entry.clues);
        when 'framing' then return jsonb_build_object('text',entry.framing);
        when 'light' then return jsonb_build_object('text',entry.light);
        else raise exception 'invalid_question';
      end case;
    when 'follow','unfollow','block','unblock','report' then
      if action='report' then
        insert into sisi.guide_reports(reporter,target,reason) values(me,entry.target,payload->>'reason')
          on conflict(reporter,target) do update set reason=excluded.reason,created=now(),resolved=null
            where guide_reports.resolved is not null;
      end if;
      if action='unblock' and current_state is distinct from 'block' then return 'true'::jsonb; end if;
      insert into sisi.guide_state(owner,guide,relation)
        values(me,slug,case when action='follow' then 'follow' when action in ('block','report') then 'block' else 'none' end)
        on conflict(owner,guide) do update set relation=excluded.relation;
      return 'true'::jsonb;
    else raise exception 'unsupported';
  end case;
end $$;
revoke all on function sisi.guides(text,jsonb) from public,anon,authenticated;
grant execute on function sisi.guides(text,jsonb) to authenticated;
create function public.sisi_guides(action text,payload jsonb default '{}') returns jsonb
language sql security invoker set search_path='' as $$ select sisi.guides($1,$2) $$;
revoke all on function public.sisi_guides(text,jsonb) from public,anon,authenticated;
grant execute on function public.sisi_guides(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
