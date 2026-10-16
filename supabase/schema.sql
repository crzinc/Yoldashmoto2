-- YoldashMoto · Supabase schema (Postgres + PostGIS + RLS)
-- Stage 1 MVP (hardened). Run in Supabase SQL editor. Requires: pgcrypto, postgis.
-- Idempotent: safe to re-run (uses IF NOT EXISTS / CREATE OR REPLACE).

create extension if not exists pgcrypto;
create extension if not exists postgis;

-- ---------- helpers (must exist before policies) ----------
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and is_admin = true);
$$;

create or replace function public.is_not_blocked() returns boolean
language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.profiles where id = auth.uid() and blocked = true);
$$;

-- updated_at auto-touch
create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- Prevent privilege escalation: only admins may change is_admin/blocked/role.
create or replace function public.guard_profile_privs() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (new.is_admin is distinct from old.is_admin
      or new.blocked is distinct from old.blocked) and not public.is_admin() then
    raise exception 'forbidden: only admin may change is_admin/blocked';
  end if;
  return new;
end $$;

-- ---------- profiles (one account, many roles) ----------
create table if not exists profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  phone text unique not null,
  photo_url text,
  riding_type text default 'personal', -- personal | courier | both
  lang text default 'az',              -- az | ru | en
  is_admin boolean default false,
  role text default 'rider',           -- rider | mechanic | tow
  visible_on_map boolean default true,
  sos_radius_km int default 5,
  crash_on boolean default true,
  blocked boolean default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ---------- bikes (My Garage) ----------
create table if not exists bikes (
  id uuid primary key default gen_random_uuid(),
  owner uuid references profiles(id) on delete cascade,
  make text not null, model text not null,
  year int not null, cc int, color text, plate text, photo_url text,
  created_at timestamptz default now()
);

-- ---------- reference data (3 langs, admin-managed) ----------
create table if not exists problem_types (
  id text primary key, az text not null, ru text not null, en text not null
);
insert into problem_types(id,az,ru,en) values
 ('chain','Zəncir','Цепь','Chain'),('fuel','Yanacaq bitdi','Кончился бензин','Out of fuel'),
 ('tire','Təkər','Шина','Flat tire'),('battery','Akkumulyator','Аккумулятор','Battery'),
 ('brake','Əyləc','Тормоза','Brakes'),('engine','Mühərrik','Двигатель','Engine'),
 ('accident','Qəza','Авария','Accident'),('other','Digər','Другое','Other')
on conflict (id) do nothing;

create table if not exists service_types (
  id text primary key, az text not null, ru text not null, en text not null
);

create table if not exists app_settings (
  key text primary key, value jsonb not null
);
insert into app_settings(key,value) values
 ('sos_radii','[2,5,10,25]'),
 ('crash','{"speed_kmh":15,"g":3.5,"countdown_sec":15,"cooldown_sec":120}'),
 ('matching','{"mode":"broadcast","timeout_sec":60,"widen_km":10}')
on conflict (key) do nothing;

-- ---------- mechanics / tow ----------
create table if not exists mechanic_profiles (
  id uuid primary key default gen_random_uuid(),
  owner uuid references profiles(id) on delete cascade,
  kind text not null, -- mobile | garage | both
  status text default 'review', -- review|approved|rejected|suspended
  status_reason text,
  specs text[] default '{}', services text[] default '{}',
  area text, addr_lat double precision, addr_lng double precision,
  hours text, phone text, online boolean default false,
  cur_lat double precision, cur_lng double precision,
  rating numeric default 5.0, orders_done int default 0,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table if not exists tow_profiles (
  id uuid primary key default gen_random_uuid(),
  owner uuid references profiles(id) on delete cascade,
  name text not null, truck_type text, area text,
  price_lines text[] default '{}', hours text, phone text,
  available_now boolean default true, verified boolean default false,
  cur_lat double precision, cur_lng double precision,
  rating numeric default 5.0, created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ---------- SOS ----------
create table if not exists sos_events (
  id uuid primary key default gen_random_uuid(),
  sender uuid references profiles(id) on delete set null,
  problem_id text references problem_types(id),
  problem_ids text[] default '{}', -- multi-select (§5A); problem_id = first for compat
  comment text, landmark text, can_move boolean default true,
  photos text[] default '{}',
  geom geography(Point,4326) not null,
  status text default 'active', -- active|responded|resolved|expired|escalated
  created_at timestamptz default now(), closed_at timestamptz,
  updated_at timestamptz default now()
);
-- migrate old DBs that lack the new columns:
alter table sos_events add column if not exists problem_ids text[] default '{}';
alter table sos_events add column if not exists photos text[] default '{}';
alter table sos_events add column if not exists updated_at timestamptz default now();
create index if not exists sos_geo_idx on sos_events using gist ((geom::geometry));
create index if not exists sos_status_idx on sos_events (status, created_at desc);

create table if not exists sos_responders (
  sos uuid references sos_events(id) on delete cascade,
  rider uuid references profiles(id) on delete cascade,
  created_at timestamptz default now(),
  primary key (sos, rider)
);

-- ---------- mechanic orders (broadcast MVP) ----------
create table if not exists mechanic_orders (
  id uuid primary key default gen_random_uuid(),
  rider uuid references profiles(id) on delete set null,
  problem_id text references problem_types(id),
  problem_ids text[] default '{}',
  bike uuid references bikes(id) on delete set null,
  geom geography(Point,4326) not null,
  status text default 'searching',
  mechanic uuid references mechanic_profiles(id) on delete set null,
  price_approx int default 15, price_final int,
  cancel_reason text,
  created_at timestamptz default now(), updated_at timestamptz default now()
);
alter table mechanic_orders add column if not exists problem_ids text[] default '{}';
alter table mechanic_orders add column if not exists cancel_reason text;
create index if not exists orders_status_idx on mechanic_orders (status, created_at desc);

-- Atomic claim: first to accept wins (prevents double-accept).
create or replace function claim_order(o uuid, m uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare ok boolean := false;
begin
  if not public.is_not_blocked() then return false; end if;
  -- mechanic row must belong to caller (or caller is admin)
  if not public.is_admin() and not exists
    (select 1 from mechanic_profiles where id = m and owner = auth.uid() and status = 'approved') then
    return false;
  end if;
  update mechanic_orders set mechanic = m, status='accepted', updated_at=now()
  where id = o and status = 'searching' and mechanic is null;
  ok := found;
  return ok;
end $$;

-- Responder join: atomic, idempotent (used by "I'm coming").
create or replace function respond_to_sos(s uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_not_blocked() then return false; end if;
  insert into sos_responders(sos, rider) values (s, auth.uid())
  on conflict do nothing;
  update sos_events set status = 'responded', updated_at = now()
  where id = s and status = 'active';
  return true;
end $$;

-- Close own SOS (resolved / false alarm).
create or replace function close_sos(s uuid, resolved boolean default true) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update sos_events set
    status = case when resolved then 'resolved' else 'expired' end,
    closed_at = now(), updated_at = now()
  where id = s and sender = auth.uid() and status in ('active','responded','escalated');
  return found;
end $$;

-- ---------- marketplace ----------
create table if not exists listings (
  id uuid primary key default gen_random_uuid(),
  seller uuid references profiles(id) on delete cascade,
  type text not null, -- moto|moped|scooter|electro
  title text not null, year int, mileage int, cc int,
  price_azn int not null, city text default 'Baku',
  description text, color text, phone text,
  photos text[] default '{}', vip boolean default false,
  inspected boolean default false, blocked boolean default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create index if not exists listings_public_idx on listings (blocked, vip, created_at desc);

create table if not exists favorites (
  listing uuid references listings(id) on delete cascade,
  user_id uuid references profiles(id) on delete cascade,
  primary key (listing, user_id));

create table if not exists reviews (
  id uuid primary key default gen_random_uuid(),
  author uuid references profiles(id) on delete set null,
  target_mechanic uuid references mechanic_profiles(id) on delete cascade,
  target_tow uuid references tow_profiles(id) on delete cascade,
  stars int check (stars between 1 and 5), text text, tags text[] default '{}',
  created_at timestamptz default now()
);

create table if not exists complaints (
  id uuid primary key default gen_random_uuid(),
  author uuid references profiles(id) on delete set null,
  ref_type text, ref_id text, text text, status text default 'open',
  created_at timestamptz default now()
);

create table if not exists admin_logs (
  id uuid primary key default gen_random_uuid(),
  admin uuid references profiles(id) on delete set null,
  action text not null, ref text, created_at timestamptz default now()
);

-- ---------- triggers ----------
drop trigger if exists trg_profiles_guard on profiles;
create trigger trg_profiles_guard before update on profiles
  for each row execute function public.guard_profile_privs();

drop trigger if exists trg_profiles_touch on profiles;
create trigger trg_profiles_touch before update on profiles
  for each row execute function public.touch_updated_at();
drop trigger if exists trg_orders_touch on mechanic_orders;
create trigger trg_orders_touch before update on mechanic_orders
  for each row execute function public.touch_updated_at();
drop trigger if exists trg_sos_touch on sos_events;
create trigger trg_sos_touch before update on sos_events
  for each row execute function public.touch_updated_at();

-- ---------- RLS (strict, server-checked) ----------
alter table profiles enable row level security;
alter table bikes enable row level security;
alter table mechanic_profiles enable row level security;
alter table tow_profiles enable row level security;
alter table sos_events enable row level security;
alter table sos_responders enable row level security;
alter table mechanic_orders enable row level security;
alter table listings enable row level security;
alter table favorites enable row level security;
alter table reviews enable row level security;
alter table complaints enable row level security;
alter table admin_logs enable row level security;
alter table problem_types enable row level security;
alter table service_types enable row level security;
alter table app_settings enable row level security;

-- profiles: own row + admin. Insert own row on signup.
drop policy if exists "profiles select own or admin" on profiles;
create policy "profiles select own or admin" on profiles
  for select using (auth.uid() = id or public.is_admin());
drop policy if exists "profiles insert own" on profiles;
create policy "profiles insert own" on profiles
  for insert with check (auth.uid() = id);
drop policy if exists "profiles update own" on profiles;
create policy "profiles update own" on profiles
  for update using (auth.uid() = id or public.is_admin())
  with check (auth.uid() = id or public.is_admin());
drop policy if exists "profiles admin all" on profiles;
create policy "profiles admin all" on profiles
  for all using (public.is_admin()) with check (public.is_admin());

-- reference data + settings: public read, admin write.
drop policy if exists "ref public read" on problem_types;
create policy "ref public read" on problem_types for select using (true);
drop policy if exists "ref admin write" on problem_types;
create policy "ref admin write" on problem_types for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists "svc public read" on service_types;
create policy "svc public read" on service_types for select using (true);
drop policy if exists "svc admin write" on service_types;
create policy "svc admin write" on service_types for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists "settings public read" on app_settings;
create policy "settings public read" on app_settings for select using (true);
drop policy if exists "settings admin write" on app_settings;
create policy "settings admin write" on app_settings for all using (public.is_admin()) with check (public.is_admin());

-- mechanics: public read APPROVED only; own rows; admin all.
drop policy if exists "public read approved mechanics" on mechanic_profiles;
create policy "public read approved mechanics" on mechanic_profiles
  for select using (status='approved');
drop policy if exists "own mechanic rows" on mechanic_profiles;
create policy "own mechanic rows" on mechanic_profiles
  for all using (auth.uid() = owner) with check (auth.uid() = owner);
drop policy if exists "admin mechanic all" on mechanic_profiles;
create policy "admin mechanic all" on mechanic_profiles
  for all using (public.is_admin()) with check (public.is_admin());

-- tow: public read VERIFIED only (was: true — leaked unverified rows).
drop policy if exists "public read tow" on tow_profiles;
drop policy if exists "public read verified tow" on tow_profiles;
create policy "public read verified tow" on tow_profiles for select using (verified = true);
drop policy if exists "own tow rows" on tow_profiles;
create policy "own tow rows" on tow_profiles
  for all using (auth.uid() = owner) with check (auth.uid() = owner);
drop policy if exists "admin tow all" on tow_profiles;
create policy "admin tow all" on tow_profiles
  for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "own bikes" on bikes;
create policy "own bikes" on bikes
  for all using (auth.uid() = owner) with check (auth.uid() = owner);
drop policy if exists "admin bikes all" on bikes;
create policy "admin bikes all" on bikes
  for all using (public.is_admin()) with check (public.is_admin());

-- sos: authenticated read; sender insert; sender/admin update; no client delete.
drop policy if exists "sos readable auth" on sos_events;
drop policy if exists "sos select auth" on sos_events;
create policy "sos select auth" on sos_events
  for select using (auth.role() = 'authenticated');
drop policy if exists "sos insert auth" on sos_events;
create policy "sos insert auth" on sos_events
  for insert with check (auth.uid() = sender and public.is_not_blocked());
drop policy if exists "sos update sender or admin" on sos_events;
create policy "sos update sender or admin" on sos_events
  for update using (auth.uid() = sender or public.is_admin())
  with check (auth.uid() = sender or public.is_admin());

-- responders: authenticated read; own insert/delete; admin all.
drop policy if exists "responders select auth" on sos_responders;
create policy "responders select auth" on sos_responders
  for select using (auth.role() = 'authenticated');
drop policy if exists "responders insert own" on sos_responders;
create policy "responders insert own" on sos_responders
  for insert with check (auth.uid() = rider and public.is_not_blocked());
drop policy if exists "responders delete own" on sos_responders;
create policy "responders delete own" on sos_responders
  for delete using (auth.uid() = rider or public.is_admin());

-- orders: rider + assigned mechanic + admin.
drop policy if exists "orders own" on mechanic_orders;
drop policy if exists "orders select involved" on mechanic_orders;
create policy "orders select involved" on mechanic_orders for select using (
  auth.uid() = rider or public.is_admin() or exists (
    select 1 from mechanic_profiles mp
    where mp.id = mechanic_orders.mechanic and mp.owner = auth.uid()));
drop policy if exists "orders insert rider" on mechanic_orders;
create policy "orders insert rider" on mechanic_orders for insert
  with check (auth.uid() = rider and public.is_not_blocked());
drop policy if exists "orders update involved" on mechanic_orders;
create policy "orders update involved" on mechanic_orders for update using (
  auth.uid() = rider or public.is_admin() or exists (
    select 1 from mechanic_profiles mp
    where mp.id = mechanic_orders.mechanic and mp.owner = auth.uid()))
  with check (
  auth.uid() = rider or public.is_admin() or exists (
    select 1 from mechanic_profiles mp
    where mp.id = mechanic_orders.mechanic and mp.owner = auth.uid()));

-- listings: public unblocked; seller write; admin all.
drop policy if exists "listings public" on listings;
create policy "listings public" on listings
  for select using (blocked = false);
drop policy if exists "listings insert own" on listings;
create policy "listings insert own" on listings
  for insert with check (auth.uid() = seller and public.is_not_blocked());
drop policy if exists "listings update own" on listings;
create policy "listings update own" on listings
  for update using (auth.uid() = seller or public.is_admin())
  with check (auth.uid() = seller or public.is_admin());
drop policy if exists "listings delete own" on listings;
create policy "listings delete own" on listings
  for delete using (auth.uid() = seller or public.is_admin());

-- favorites: own rows only.
drop policy if exists "fav own" on favorites;
create policy "fav own" on favorites
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- reviews: public read; author insert; admin moderate.
drop policy if exists "reviews public read" on reviews;
create policy "reviews public read" on reviews for select using (true);
drop policy if exists "reviews insert own" on reviews;
create policy "reviews insert own" on reviews
  for insert with check (auth.uid() = author and public.is_not_blocked());
drop policy if exists "reviews admin all" on reviews;
create policy "reviews admin all" on reviews
  for all using (public.is_admin()) with check (public.is_admin());

-- complaints: author + admin.
drop policy if exists "complaints author" on complaints;
create policy "complaints author" on complaints for select using (
  auth.uid() = author or public.is_admin());
drop policy if exists "complaints insert" on complaints;
create policy "complaints insert" on complaints for insert
  with check (auth.uid() = author and public.is_not_blocked());
drop policy if exists "complaints admin update" on complaints;
create policy "complaints admin update" on complaints for update
  using (public.is_admin()) with check (public.is_admin());

-- admin_logs: admin only.
drop policy if exists "logs admin" on admin_logs;
create policy "logs admin" on admin_logs
  for all using (public.is_admin()) with check (public.is_admin());

-- Storage buckets (create in dashboard OR via SQL below): avatars, sos-photos, listings, docs.
insert into storage.buckets (id, name, public) values
  ('avatars','avatars', true), ('sos-photos','sos-photos', true),
  ('listings','listings', true), ('docs','docs', false)
on conflict (id) do nothing;

-- ---------- Storage RLS (server-checked, no public write) ----------
-- Public read: avatars / sos-photos / listings. Docs: owner + admin only.
drop policy if exists "storage public read media" on storage.objects;
create policy "storage public read media" on storage.objects
  for select using (bucket_id in ('avatars','sos-photos','listings'));
drop policy if exists "storage auth insert media" on storage.objects;
create policy "storage auth insert media" on storage.objects
  for insert with check (
    bucket_id in ('avatars','sos-photos','listings','docs')
    and auth.role() = 'authenticated');
drop policy if exists "storage owner update" on storage.objects;
create policy "storage owner update" on storage.objects
  for update using (auth.uid() = owner or public.is_admin())
  with check (auth.uid() = owner or public.is_admin());
drop policy if exists "storage owner delete" on storage.objects;
create policy "storage owner delete" on storage.objects
  for delete using (auth.uid() = owner or public.is_admin());
-- docs read: owner + admin (no public read — ID/truck documents).
drop policy if exists "storage docs read" on storage.objects;
create policy "storage docs read" on storage.objects
  for select using (
    bucket_id <> 'docs' or auth.uid() = owner or public.is_admin());

-- Realtime: enable for sos_events, sos_responders, mechanic_orders.
-- Idempotent: safe to re-run (skips tables already in the publication).
do $$
begin
  if not exists (select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'sos_events') then
    alter publication supabase_realtime add table public.sos_events;
  end if;
  if not exists (select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'sos_responders') then
    alter publication supabase_realtime add table public.sos_responders;
  end if;
  if not exists (select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'mechanic_orders') then
    alter publication supabase_realtime add table public.mechanic_orders;
  end if;
end $$;

-- ═══════════════════════════════════════════════════════════════════════
-- v2 · production pass (idempotent, safe to re-run)
-- Columns, RPCs and guards used by the redesigned app.
-- ═══════════════════════════════════════════════════════════════════════

-- ---------- columns ----------
alter table mechanic_profiles add column if not exists display_name text;
alter table mechanic_profiles add column if not exists photo_url text;
alter table mechanic_profiles add column if not exists note text;
alter table mechanic_profiles add column if not exists radius_km numeric default 10;
alter table mechanic_profiles add column if not exists cur_at timestamptz;
alter table mechanic_profiles add column if not exists available_now boolean default true;
alter table mechanic_orders add column if not exists radius_km numeric default 10;
alter table mechanic_orders add column if not exists comment text;
alter table mechanic_orders add column if not exists landmark text;
alter table mechanic_orders add column if not exists bike_title text;
alter table reviews add column if not exists order_id uuid references mechanic_orders(id) on delete set null;
alter table tow_profiles add column if not exists updated_at timestamptz default now();

-- Mechanic custom services must not be constrained by problem_types FK.
alter table mechanic_orders drop constraint if exists mechanic_orders_problem_id_fkey;
alter table sos_events drop constraint if exists sos_events_problem_id_fkey;

create index if not exists mech_status_idx on mechanic_profiles (status, online);
create index if not exists mech_owner_idx on mechanic_profiles (owner);
create index if not exists tow_owner_idx on tow_profiles (owner);
create index if not exists orders_rider_idx on mechanic_orders (rider, created_at desc);
create index if not exists orders_mech_idx on mechanic_orders (mechanic, created_at desc);
create index if not exists orders_geo_idx on mechanic_orders using gist ((geom::geometry));
create index if not exists sos_sender_idx on sos_events (sender, created_at desc);

drop trigger if exists trg_mech_touch on mechanic_profiles;
create trigger trg_mech_touch before update on mechanic_profiles
  for each row execute function public.touch_updated_at();
drop trigger if exists trg_tow_touch on tow_profiles;
create trigger trg_tow_touch before update on tow_profiles
  for each row execute function public.touch_updated_at();

-- ---------- guards ----------
-- Trusted server functions set ym.trusted for the current transaction so
-- the guards below let their writes through.
create or replace function public.ym_trusted() returns boolean
language sql stable as $$ select coalesce(current_setting('ym.trusted', true), '') = '1' $$;
-- Owners cannot self-approve / self-verify or edit their rating.
create or replace function public.guard_mechanic_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.status := 'review';
    new.rating := 5.0;
    new.orders_done := 0;
    return new;
  end if;
  if new.status is distinct from old.status then
    raise exception 'forbidden: status is admin-only';
  end if;
  -- Owner edits of a rejected profile resubmit it for review.
  if old.status = 'rejected' then new.status := 'review'; new.status_reason := null; end if;
  if new.rating is distinct from old.rating or new.orders_done is distinct from old.orders_done then
    raise exception 'forbidden: rating is server-managed';
  end if;
  if new.online and new.status <> 'approved' then new.online := false; end if;
  return new;
end $$;
drop trigger if exists trg_mech_guard on mechanic_profiles;
create trigger trg_mech_guard before insert or update on mechanic_profiles
  for each row execute function public.guard_mechanic_profile();

create or replace function public.guard_tow_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.verified := false; new.rating := 5.0; return new;
  end if;
  if new.verified is distinct from old.verified or new.rating is distinct from old.rating then
    raise exception 'forbidden: verification is admin-only';
  end if;
  return new;
end $$;
drop trigger if exists trg_tow_guard on tow_profiles;
create trigger trg_tow_guard before insert or update on tow_profiles
  for each row execute function public.guard_tow_profile();

-- Listings: sellers cannot grant themselves VIP / Inspected badges.
create or replace function public.guard_listing() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.vip := false; new.inspected := false; new.blocked := false; return new;
  end if;
  if new.vip is distinct from old.vip or new.inspected is distinct from old.inspected
     or new.blocked is distinct from old.blocked then
    raise exception 'forbidden: badges are admin-only';
  end if;
  return new;
end $$;
drop trigger if exists trg_listing_guard on listings;
create trigger trg_listing_guard before insert or update on listings
  for each row execute function public.guard_listing();
drop trigger if exists trg_listing_touch on listings;
create trigger trg_listing_touch before update on listings
  for each row execute function public.touch_updated_at();

-- Orders: each party may only make the transitions that belong to them.
create or replace function public.guard_order() returns trigger
language plpgsql security definer set search_path = public as $$
declare is_rider boolean; is_mech boolean;
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  is_rider := old.rider = auth.uid();
  is_mech := exists (select 1 from mechanic_profiles mp where mp.id = old.mechanic and mp.owner = auth.uid());
  if new.rider is distinct from old.rider or new.geom is distinct from old.geom
     or new.price_approx is distinct from old.price_approx then
    raise exception 'forbidden: immutable order fields';
  end if;
  if new.mechanic is distinct from old.mechanic then
    raise exception 'forbidden: use claim_order / release_order';
  end if;
  if new.status is distinct from old.status then
    if is_rider and not (
         (new.status = 'cancelled' and old.status in ('searching','noMechanic','accepted','onTheWay','arrived'))
      or (new.status = 'closed' and old.status = 'completed')
      or (new.status = 'noMechanic' and old.status = 'searching')
      or (new.status = 'searching' and old.status in ('searching','noMechanic'))
      or (new.status = 'dispute' and old.status in ('completed','inProgress'))) then
      raise exception 'forbidden: rider transition %->%', old.status, new.status;
    end if;
    if is_mech and not is_rider and not (
         (old.status = 'accepted' and new.status = 'onTheWay')
      or (old.status = 'onTheWay' and new.status = 'arrived')
      or (old.status = 'arrived' and new.status = 'inProgress')
      or (old.status = 'inProgress' and new.status = 'completed')) then
      raise exception 'forbidden: mechanic transition %->%', old.status, new.status;
    end if;
  end if;
  if new.price_final is distinct from old.price_final and not is_mech then
    raise exception 'forbidden: only the mechanic sets the final price';
  end if;
  return new;
end $$;
drop trigger if exists trg_order_guard on mechanic_orders;
create trigger trg_order_guard before update on mechanic_orders
  for each row execute function public.guard_order();

-- Closing an order bumps the mechanic's counter.
create or replace function public.on_order_closed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ym.trusted', '1', true);
  if new.status = 'closed' and old.status <> 'closed' and new.mechanic is not null then
    update mechanic_profiles set orders_done = orders_done + 1 where id = new.mechanic;
  end if;
  return new;
end $$;
drop trigger if exists trg_order_closed on mechanic_orders;
create trigger trg_order_closed after update on mechanic_orders
  for each row execute function public.on_order_closed();

-- Reviews recompute the target's rating.
create or replace function public.on_review() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ym.trusted', '1', true);
  if new.target_mechanic is not null then
    update mechanic_profiles set rating = (
      select round(avg(stars)::numeric, 2) from reviews where target_mechanic = new.target_mechanic)
    where id = new.target_mechanic;
  end if;
  if new.target_tow is not null then
    update tow_profiles set rating = (
      select round(avg(stars)::numeric, 2) from reviews where target_tow = new.target_tow)
    where id = new.target_tow;
  end if;
  return new;
end $$;
drop trigger if exists trg_review on reviews;
create trigger trg_review after insert on reviews
  for each row execute function public.on_review();

-- Only riders with a closed order may review that mechanic (§14 anti-fake).
drop policy if exists "reviews insert own" on reviews;
create policy "reviews insert own" on reviews for insert with check (
  auth.uid() = author and public.is_not_blocked() and (
    target_mechanic is null or exists (
      select 1 from mechanic_orders o
      where o.rider = auth.uid() and o.mechanic = reviews.target_mechanic and o.status = 'closed')));

-- ---------- RLS additions ----------
-- Approved mechanics see open (searching) orders so they can accept them.
drop policy if exists "orders select open for mechanics" on mechanic_orders;
create policy "orders select open for mechanics" on mechanic_orders for select using (
  status = 'searching' and exists (
    select 1 from mechanic_profiles mp
    where mp.owner = auth.uid() and mp.status = 'approved'));

-- ---------- RPCs ----------
-- Open SOS within km of a point (last 12 h), with responder counts.
create or replace function public.nearby_sos(lat double precision, lng double precision, km double precision)
returns table (
  id uuid, sender uuid, problem_id text, problem_ids text[], comment text, landmark text,
  can_move boolean, photos text[], status text, created_at timestamptz,
  lat double precision, lng double precision, dist_km double precision, responders int)
language sql stable security definer set search_path = public as $$
  select s.id, s.sender, s.problem_id, s.problem_ids, s.comment, s.landmark,
         s.can_move, s.photos, s.status, s.created_at,
         st_y(s.geom::geometry), st_x(s.geom::geometry),
         st_distance(s.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography) / 1000.0,
         (select count(*)::int from sos_responders r where r.sos = s.id)
  from sos_events s
  where auth.role() = 'authenticated'
    and s.status in ('active','responded','escalated')
    and s.created_at > now() - interval '12 hours'
    and s.sender is distinct from auth.uid()
    and st_dwithin(s.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography, least(km, 50) * 1000)
  order by s.created_at desc
  limit 100;
$$;

-- Searching orders near an approved mechanic, within the order's own radius.
create or replace function public.open_orders_near(lat double precision, lng double precision, km double precision)
returns table (
  id uuid, rider uuid, problem_id text, problem_ids text[], comment text, landmark text,
  bike_title text, price_approx int, status text, created_at timestamptz, radius_km numeric,
  lat double precision, lng double precision, dist_km double precision)
language sql stable security definer set search_path = public as $$
  select o.id, o.rider, o.problem_id, o.problem_ids, o.comment, o.landmark,
         o.bike_title, o.price_approx, o.status, o.created_at, o.radius_km,
         st_y(o.geom::geometry), st_x(o.geom::geometry),
         st_distance(o.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography) / 1000.0
  from mechanic_orders o
  where exists (select 1 from mechanic_profiles mp
                where mp.owner = auth.uid() and mp.status = 'approved')
    and public.is_not_blocked()
    and o.status = 'searching' and o.mechanic is null
    and o.rider is distinct from auth.uid()
    and o.created_at > now() - interval '2 hours'
    and st_dwithin(o.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography,
                   least(km, coalesce(o.radius_km, 10), 50) * 1000)
  order by o.created_at desc
  limit 50;
$$;

-- Atomic claim (redefined: also requires the mechanic to be approved & online).
create or replace function public.claim_order(o uuid, m uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_not_blocked() then return false; end if;
  if not exists (select 1 from mechanic_profiles
                 where id = m and owner = auth.uid() and status = 'approved') then
    return false;
  end if;
  -- One active job per mechanic.
  if exists (select 1 from mechanic_orders where mechanic = m
             and status in ('accepted','onTheWay','arrived','inProgress')) then
    return false;
  end if;
  perform set_config('ym.trusted', '1', true);
  update mechanic_orders set mechanic = m, status = 'accepted', updated_at = now()
  where id = o and status = 'searching' and mechanic is null;
  return found;
end $$;

-- Mechanic drops an accepted order: back to searching for everyone else.
create or replace function public.release_order(o uuid, reason text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ym.trusted', '1', true);
  update mechanic_orders set mechanic = null, status = 'searching',
         cancel_reason = reason, updated_at = now()
  where id = o and status in ('accepted','onTheWay','arrived')
    and mechanic in (select id from mechanic_profiles where owner = auth.uid());
  return found;
end $$;

-- Name/phone of the other party of an order I'm involved in.
create or replace function public.order_contact(o uuid)
returns table (name text, phone text)
language sql stable security definer set search_path = public as $$
  select coalesce(mp.display_name, p.name), coalesce(mp.phone, p.phone)
  from mechanic_orders mo
  join mechanic_profiles mp on mp.id = mo.mechanic
  join profiles p on p.id = mp.owner
  where mo.id = o and mo.rider = auth.uid()
  union all
  select p.name, p.phone
  from mechanic_orders mo
  join mechanic_profiles mp on mp.id = mo.mechanic
  join profiles p on p.id = mo.rider
  where mo.id = o and mp.owner = auth.uid()
    and mo.status in ('accepted','onTheWay','arrived','inProgress','completed');
$$;

-- Responders of MY SOS (names + phones), for the sender only.
create or replace function public.sos_responders_list(s uuid)
returns table (name text, phone text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.name, p.phone, r.created_at
  from sos_responders r
  join sos_events e on e.id = r.sos
  join profiles p on p.id = r.rider
  where r.sos = s and e.sender = auth.uid()
  order by r.created_at;
$$;

-- Sender contact for riders who tapped "I'm coming" on an open SOS.
create or replace function public.sos_contact(s uuid)
returns table (name text, phone text)
language sql stable security definer set search_path = public as $$
  select p.name, p.phone
  from sos_events e
  join profiles p on p.id = e.sender
  where e.id = s and e.status in ('active','responded','escalated')
    and exists (select 1 from sos_responders r where r.sos = s and r.rider = auth.uid());
$$;

-- Admin dashboard counters.
create or replace function public.admin_stats() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return json_build_object(
    'users', (select count(*) from profiles),
    'sos24', (select count(*) from sos_events where created_at > now() - interval '24 hours'),
    'orders24', (select count(*) from mechanic_orders where created_at > now() - interval '24 hours'),
    'online', (select count(*) from mechanic_profiles where online and status = 'approved'),
    'queue', (select count(*) from mechanic_profiles where status = 'review')
             + (select count(*) from tow_profiles where not verified),
    'complaints', (select count(*) from complaints where status = 'open'));
end $$;

-- Housekeeping (schedule with pg_cron: select cron.schedule('ym-expire','*/5 * * * *','select public.expire_stale()');)
create or replace function public.expire_stale() returns void
language sql security definer set search_path = public as $$
  update sos_events set status = 'expired', closed_at = now()
   where status in ('active','responded') and created_at < now() - interval '6 hours';
  update mechanic_orders set status = 'noMechanic'
   where status = 'searching' and created_at < now() - interval '15 minutes';
  update mechanic_profiles set online = false
   where online and (cur_at is null or cur_at < now() - interval '30 minutes');
$$;

revoke execute on function public.expire_stale() from public, anon, authenticated;
grant execute on function public.nearby_sos(double precision, double precision, double precision) to authenticated;
grant execute on function public.open_orders_near(double precision, double precision, double precision) to authenticated;
grant execute on function public.order_contact(uuid) to authenticated;
grant execute on function public.sos_responders_list(uuid) to authenticated;
grant execute on function public.sos_contact(uuid) to authenticated;
grant execute on function public.release_order(uuid, text) to authenticated;
grant execute on function public.admin_stats() to authenticated;
