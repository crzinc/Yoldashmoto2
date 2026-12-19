-- YoldashMoto · friends, live location, group rides, live-location links,
-- saved listing searches and bike service reminders.
-- Safe to run again. Tables are reached only through the functions below
-- (security definer), except saved_searches (own rows) and bikes.

-- ───────────── Friends ─────────────
create table if not exists friendships (
  requester uuid not null references profiles(id) on delete cascade,
  addressee uuid not null references profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  primary key (requester, addressee),
  check (requester <> addressee)
);
create index if not exists friendships_addressee_idx on friendships (addressee);
alter table friendships enable row level security;

alter table profiles add column if not exists share_with_friends boolean not null default true;

create or replace function public.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from friendships
    where status = 'accepted'
      and ((requester = a and addressee = b) or (requester = b and addressee = a)));
$$;

-- 'sent' | 'accepted' (they had asked you) | 'already' | 'not_found' | 'self' | 'blocked'
create or replace function public.friend_request(p_username text) returns text
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); other uuid;
begin
  if me is null then raise exception 'auth_required'; end if;
  select id into other from profiles where lower(username) = lower(trim(leading '@' from trim(p_username)));
  if other is null then return 'not_found'; end if;
  if other = me then return 'self'; end if;
  if exists (select 1 from user_blocks where (blocker = me and blocked = other) or (blocker = other and blocked = me)) then
    return 'blocked';
  end if;
  if public.are_friends(me, other) then return 'already'; end if;
  if exists (select 1 from friendships where requester = other and addressee = me) then
    update friendships set status = 'accepted' where requester = other and addressee = me;
    return 'accepted';
  end if;
  if (select count(*) from friendships where requester = me and status = 'pending') >= 50 then
    raise exception 'rate_limited';
  end if;
  insert into friendships (requester, addressee) values (me, other) on conflict do nothing;
  return 'sent';
end $$;

create or replace function public.friend_respond(p_other uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if p_accept then
    update friendships set status = 'accepted' where requester = p_other and addressee = me and status = 'pending';
  else
    delete from friendships where requester = p_other and addressee = me and status = 'pending';
  end if;
end $$;

-- Unfriend, or take back a request.
create or replace function public.friend_remove(p_other uuid) returns void
language sql security definer set search_path = public as $$
  delete from friendships
   where (requester = auth.uid() and addressee = p_other) or (requester = p_other and addressee = auth.uid());
$$;

-- state: friend | incoming | outgoing
create or replace function public.friends_list()
returns table (id uuid, name text, username text, state text)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.username,
         case when f.status = 'accepted' then 'friend' when f.requester = auth.uid() then 'outgoing' else 'incoming' end
    from friendships f
    join profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end
   where auth.uid() in (f.requester, f.addressee)
   order by f.status desc, p.name;
$$;

-- ───────────── Live location ─────────────
create table if not exists live_locations (
  user_id uuid primary key references profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  speed_kmh real,
  heading real,
  updated_at timestamptz not null default now()
);
alter table live_locations enable row level security;

create or replace function public.live_ping(p_lat double precision, p_lng double precision, p_kmh real, p_heading real)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then return; end if;
  if p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'bad_point'; end if;
  insert into live_locations (user_id, lat, lng, speed_kmh, heading, updated_at)
    values (me, p_lat, p_lng, least(greatest(coalesce(p_kmh, 0), 0), 250), p_heading, now())
    on conflict (user_id) do update
      set lat = excluded.lat, lng = excluded.lng, speed_kmh = excluded.speed_kmh,
          heading = excluded.heading, updated_at = now();
end $$;

-- Ghost mode: off hides you from friends at once.
create or replace function public.set_friend_sharing(p_on boolean) returns void
language sql security definer set search_path = public as $$
  update profiles set share_with_friends = p_on where id = auth.uid();
$$;

-- Friends who share, seen in the last 12 hours.
create or replace function public.friends_live()
returns table (id uuid, name text, username text, lat double precision, lng double precision,
               speed_kmh real, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.username, l.lat, l.lng, l.speed_kmh, l.updated_at
    from friendships f
    join profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end
    join live_locations l on l.user_id = p.id
   where f.status = 'accepted' and auth.uid() in (f.requester, f.addressee)
     and p.share_with_friends and l.updated_at > now() - interval '12 hours';
$$;

-- ───────────── Group rides ─────────────
create table if not exists rides (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references profiles(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  code text not null unique,
  created_at timestamptz not null default now(),
  ended_at timestamptz
);
create table if not exists ride_members (
  ride uuid not null references rides(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (ride, user_id)
);
create index if not exists ride_members_user_idx on ride_members (user_id);
alter table rides enable row level security;
alter table ride_members enable row level security;

-- The ride you are in: not ended, started in the last 24 hours.
create or replace function public.my_ride_id() returns uuid
language sql stable security definer set search_path = public as $$
  select r.id from rides r join ride_members m on m.ride = r.id
   where m.user_id = auth.uid() and r.ended_at is null and r.created_at > now() - interval '24 hours'
   order by m.joined_at desc limit 1;
$$;

create or replace function public.ride_leave() returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r uuid;
begin
  for r in select m.ride from ride_members m where m.user_id = me loop
    delete from ride_members where ride = r and user_id = me;
    -- The last one out, or the leader, ends the ride.
    update rides set ended_at = now()
     where id = r and ended_at is null
       and (owner = me or not exists (select 1 from ride_members where ride = r));
  end loop;
end $$;

create or replace function public.ride_create(p_name text) returns json
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); rid uuid; c text;
begin
  if me is null then raise exception 'auth_required'; end if;
  if (select count(*) from rides where owner = me and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'rate_limited';
  end if;
  perform public.ride_leave();
  loop
    c := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
    exit when not exists (select 1 from rides where code = c);
  end loop;
  insert into rides (owner, name, code) values (me, left(trim(p_name), 60), c) returning id into rid;
  insert into ride_members (ride, user_id) values (rid, me);
  return json_build_object('id', rid, 'code', c);
end $$;

-- null = no such ride
create or replace function public.ride_join(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); rid uuid;
begin
  if me is null then raise exception 'auth_required'; end if;
  select id into rid from rides
   where code = upper(trim(p_code)) and ended_at is null and created_at > now() - interval '24 hours';
  if rid is null then return null; end if;
  if (select count(*) from ride_members where ride = rid) >= 30 then raise exception 'ride_full'; end if;
  if rid is distinct from public.my_ride_id() then perform public.ride_leave(); end if;
  insert into ride_members (ride, user_id) values (rid, me) on conflict do nothing;
  return rid;
end $$;

create or replace function public.ride_mine()
returns table (id uuid, name text, code text, owner uuid, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.id, r.name, r.code, r.owner, r.created_at from rides r where r.id = public.my_ride_id();
$$;

-- Everyone in your ride with their last position (in a ride you share with it).
create or replace function public.ride_live()
returns table (id uuid, name text, username text, lat double precision, lng double precision,
               speed_kmh real, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.username, l.lat, l.lng, l.speed_kmh, l.updated_at
    from ride_members m
    join profiles p on p.id = m.user_id
    left join live_locations l on l.user_id = m.user_id and l.updated_at > now() - interval '12 hours'
   where m.ride = public.my_ride_id();
$$;

-- ───────────── Live-location links (for people without the app) ─────────────
create table if not exists share_links (
  token text primary key,
  user_id uuid not null references profiles(id) on delete cascade,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists share_links_user_idx on share_links (user_id);
alter table share_links enable row level security;

create or replace function public.share_link_create(p_hours int) returns json
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); t text; e timestamptz;
begin
  if me is null then raise exception 'auth_required'; end if;
  delete from share_links where user_id = me;
  t := replace(gen_random_uuid()::text, '-', '');
  e := now() + make_interval(hours => least(greatest(coalesce(p_hours, 2), 1), 24));
  insert into share_links (token, user_id, expires_at) values (t, me, e);
  return json_build_object('token', t, 'expires_at', e);
end $$;

create or replace function public.share_link_stop() returns void
language sql security definer set search_path = public as $$
  delete from share_links where user_id = auth.uid();
$$;

create or replace function public.share_link_mine() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('token', token, 'expires_at', expires_at)
    from share_links where user_id = auth.uid() and expires_at > now();
$$;

-- Public: what the link shows (nothing once it expired or was stopped).
create or replace function public.share_link_view(p_token text)
returns table (name text, lat double precision, lng double precision, speed_kmh real,
               updated_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.name, l.lat, l.lng, l.speed_kmh, l.updated_at, s.expires_at
    from share_links s
    join profiles p on p.id = s.user_id
    left join live_locations l on l.user_id = s.user_id
   where s.token = p_token and s.expires_at > now();
$$;

revoke execute on function public.share_link_view(text) from public;
grant execute on function public.share_link_view(text) to anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'public.are_friends(uuid, uuid)', 'public.friend_request(text)', 'public.friend_respond(uuid, boolean)',
    'public.friend_remove(uuid)', 'public.friends_list()', 'public.live_ping(double precision, double precision, real, real)',
    'public.set_friend_sharing(boolean)', 'public.friends_live()', 'public.my_ride_id()', 'public.ride_leave()',
    'public.ride_create(text)', 'public.ride_join(text)', 'public.ride_mine()', 'public.ride_live()',
    'public.share_link_create(integer)', 'public.share_link_stop()', 'public.share_link_mine()'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- ───────────── Saved listing searches ─────────────
create table if not exists saved_searches (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references profiles(id) on delete cascade,
  label text not null check (char_length(label) between 1 and 120),
  type text,
  engine text,
  brand text,
  model text,
  city text,
  price_max int,
  created_at timestamptz not null default now()
);
create index if not exists saved_searches_user_idx on saved_searches (user_id);
alter table saved_searches enable row level security;
drop policy if exists "own saved searches read" on saved_searches;
create policy "own saved searches read" on saved_searches for select using (user_id = auth.uid());
drop policy if exists "own saved searches add" on saved_searches;
create policy "own saved searches add" on saved_searches for insert with check (
  user_id = auth.uid() and (select count(*) from saved_searches s where s.user_id = auth.uid()) < 10);
drop policy if exists "own saved searches delete" on saved_searches;
create policy "own saved searches delete" on saved_searches for delete using (user_id = auth.uid());

-- Who to tell about a new listing (called by the notify function).
create or replace function public.saved_search_targets(l uuid)
returns table (user_id uuid, lang text, label text)
language sql stable security definer set search_path = public as $$
  select distinct on (s.user_id) s.user_id, p.lang, s.label
    from listings x
    join saved_searches s on s.user_id is distinct from x.seller
    join profiles p on p.id = s.user_id
   where x.id = l and not x.blocked
     and (s.type is null or s.type = x.type)
     and (s.engine is null or s.engine = x.engine)
     and (s.brand is null or lower(s.brand) = lower(x.brand))
     and (s.model is null or lower(s.model) = lower(x.model))
     and (s.city is null or s.city = x.city)
     and (s.price_max is null or x.price_azn <= s.price_max)
   order by s.user_id, s.created_at;
$$;
revoke execute on function public.saved_search_targets(uuid) from public, anon, authenticated;

drop trigger if exists trg_notify_listings on listings;
create trigger trg_notify_listings after insert on listings
  for each row execute function public.ym_notify();

-- ───────────── Bike service reminders ─────────────
alter table bikes add column if not exists odometer_km int check (odometer_km between 0 and 2000000);
alter table bikes add column if not exists oil_every_km int check (oil_every_km between 100 and 100000);
alter table bikes add column if not exists oil_last_km int check (oil_last_km between 0 and 2000000);
alter table bikes add column if not exists insurance_until date;
alter table bikes add column if not exists inspection_until date;

-- Check: every new function exists.
select count(*) as functions_ready from pg_proc
 where proname in ('friend_request', 'friends_live', 'ride_create', 'ride_live', 'share_link_view', 'saved_search_targets');
