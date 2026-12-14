-- YoldashMoto · Supabase schema (Postgres + PostGIS + RLS)
-- Stage 1 MVP (hardened). Run in Supabase SQL editor. Requires: pgcrypto, postgis.
-- Idempotent: safe to re-run (uses IF NOT EXISTS / CREATE OR REPLACE).

-- Helpers below reference tables created later (fresh installs).
set check_function_bodies = off;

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
  type text not null, -- moto|moped|scooter (engine: see v3)
  title text not null, year int, mileage int, cc int,
  price_azn int not null, city text default 'Baku',
  description text, color text, phone text,
  photos text[] default '{}',
  inspected boolean default false, blocked boolean default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create index if not exists listings_public_idx on listings (blocked, created_at desc);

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

-- Tables created by an older schema may lack the column the trigger sets.
alter table profiles add column if not exists updated_at timestamptz default now();
drop trigger if exists trg_profiles_touch on profiles;
create trigger trg_profiles_touch before update on profiles
  for each row execute function public.touch_updated_at();
-- Tables created by an older schema may lack the column the trigger sets.
alter table mechanic_orders add column if not exists updated_at timestamptz default now();
drop trigger if exists trg_orders_touch on mechanic_orders;
create trigger trg_orders_touch before update on mechanic_orders
  for each row execute function public.touch_updated_at();
-- Tables created by an older schema may lack the column the trigger sets.
alter table sos_events add column if not exists updated_at timestamptz default now();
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
-- Seller and admin also see unpublished rows: without that, Postgres
-- rejects an update that hides a listing (the new row must stay visible).
drop policy if exists "listings public" on listings;
create policy "listings public" on listings
  for select using (blocked = false or auth.uid() = seller or public.is_admin());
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

-- Tables created by an older schema may lack the column the trigger sets.
alter table mechanic_profiles add column if not exists updated_at timestamptz default now();
drop trigger if exists trg_mech_touch on mechanic_profiles;
create trigger trg_mech_touch before update on mechanic_profiles
  for each row execute function public.touch_updated_at();
-- Tables created by an older schema may lack the column the trigger sets.
alter table tow_profiles add column if not exists updated_at timestamptz default now();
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

-- Listings: sellers cannot grant themselves badges (VIP: see v5).
create or replace function public.guard_listing() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.inspected := false; new.blocked := false; return new;
  end if;
  if new.inspected is distinct from old.inspected
     or new.blocked is distinct from old.blocked then
    raise exception 'forbidden: badges are admin-only';
  end if;
  return new;
end $$;
drop trigger if exists trg_listing_guard on listings;
create trigger trg_listing_guard before insert or update on listings
  for each row execute function public.guard_listing();
-- Tables created by an older schema may lack the column the trigger sets.
alter table listings add column if not exists updated_at timestamptz default now();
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
  -- "Search again" after no mechanic starts the clock again: otherwise
  -- expire_stale / open_orders_near treat the order as old at once.
  if is_rider and new.status = 'searching' and old.status = 'noMechanic' then
    new.created_at := now();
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
  perform set_config('ym.trusted', '', true);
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
-- (v8 redefines it with more columns: drop first so re-runs can change the row type.)
drop function if exists public.nearby_sos(double precision, double precision, double precision);
create function public.nearby_sos(lat double precision, lng double precision, km double precision)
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
declare ok boolean;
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
  ok := found;
  perform set_config('ym.trusted', '', true);
  return ok;
end $$;

-- Mechanic drops an accepted order: back to searching for everyone else.
create or replace function public.release_order(o uuid, reason text) returns boolean
language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  perform set_config('ym.trusted', '1', true);
  update mechanic_orders set mechanic = null, status = 'searching',
         cancel_reason = reason, updated_at = now()
  where id = o and status in ('accepted','onTheWay','arrived')
    and mechanic in (select id from mechanic_profiles where owner = auth.uid());
  ok := found;
  perform set_config('ym.trusted', '', true);
  return ok;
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
drop function if exists public.sos_responders_list(uuid);
create function public.sos_responders_list(s uuid)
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

-- ═══════════════════════════════════════════════════════════════════════
-- v3 · production hardening (idempotent, safe to re-run)
-- Privilege escalation, data exposure, abuse limits, integrity, push.
-- ═══════════════════════════════════════════════════════════════════════

create extension if not exists pg_net;

-- ---------- profiles: server-owned privileged columns ----------
alter table profiles add column if not exists last_lat double precision;
alter table profiles add column if not exists last_lng double precision;
alter table profiles add column if not exists last_at timestamptz;
alter table profiles add column if not exists emergency_contacts text[] default '{}';

-- Inserts can never grant admin / unblock (the v1 guard only covered UPDATE).
create or replace function public.guard_profile_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() then return new; end if;
  new.is_admin := false;
  new.blocked := false;
  if new.role is null or new.role not in ('rider','mechanic','tow') then new.role := 'rider'; end if;
  return new;
end $$;
drop trigger if exists trg_profiles_guard_ins on profiles;
create trigger trg_profiles_guard_ins before insert on profiles
  for each row execute function public.guard_profile_insert();

-- Updates: is_admin / blocked / phone (the login identity) are admin-only.
create or replace function public.guard_profile_privs() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if new.is_admin is distinct from old.is_admin
     or new.blocked is distinct from old.blocked
     or new.phone is distinct from old.phone then
    raise exception 'forbidden: only admin may change is_admin/blocked/phone';
  end if;
  return new;
end $$;

-- Profile row is created by the server on sign-up (no client race).
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  ph text := coalesce(nullif(m->>'phone', ''), nullif(new.phone, ''));
begin
  if ph is null then return new; end if;
  if left(ph, 1) <> '+' then ph := '+' || ph; end if;
  insert into public.profiles (id, name, phone, role, riding_type, lang)
  values (
    new.id,
    coalesce(nullif(trim(m->>'name'), ''), ph),
    ph,
    case when m->>'role' in ('rider','mechanic','tow') then m->>'role' else 'rider' end,
    case when m->>'riding' in ('personal','courier','both') then m->>'riding' else 'personal' end,
    case when m->>'lang' in ('az','ru','en') then m->>'lang' else 'az' end)
  on conflict do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- SOS: scoped reads, guarded writes, abuse limits ----------
alter table sos_events add column if not exists auto boolean default false; -- crash-detected

-- Definer helpers break the sos_events <-> sos_responders policy recursion.
create or replace function public.is_sos_responder(s uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from sos_responders where sos = s and rider = auth.uid());
$$;
create or replace function public.is_sos_sender(s uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from sos_events where id = s and sender = auth.uid());
$$;

-- Open recent SOS are visible (map + realtime); history only to the
-- sender, responders and admins.
drop policy if exists "sos select auth" on sos_events;
drop policy if exists "sos select scoped" on sos_events;
create policy "sos select scoped" on sos_events for select using (
  auth.uid() = sender or public.is_admin()
  or (auth.role() = 'authenticated'
      and status in ('active','responded','escalated')
      and created_at > now() - interval '12 hours')
  or public.is_sos_responder(id));

-- Responders list: own rows, the SOS sender, admins.
drop policy if exists "responders select auth" on sos_responders;
drop policy if exists "responders select scoped" on sos_responders;
create policy "responders select scoped" on sos_responders for select using (
  auth.uid() = rider or public.is_admin()
  or public.is_sos_sender(sos));
-- Joining goes through respond_to_sos() only (validates the SOS).
drop policy if exists "responders insert own" on sos_responders;

create or replace function public.guard_sos() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    if (select count(*) from sos_events
        where sender = new.sender and created_at > now() - interval '1 hour') >= 5 then
      raise exception 'rate_limit: too many SOS';
    end if;
    new.status := 'active';
    new.created_at := now();
    new.closed_at := null;
    -- One open SOS per rider: a new one (e.g. crash) supersedes the old.
    perform set_config('ym.trusted', '1', true);
    update sos_events set status = 'expired', closed_at = now()
     where sender = new.sender and status in ('active','responded','escalated');
    perform set_config('ym.trusted', '', true);
    return new;
  end if;
  if new.sender is distinct from old.sender or new.geom is distinct from old.geom
     or new.created_at is distinct from old.created_at
     or new.status is distinct from old.status or new.auto is distinct from old.auto then
    raise exception 'forbidden: use close_sos';
  end if;
  return new;
end $$;
drop trigger if exists trg_sos_guard on sos_events;
create trigger trg_sos_guard before insert or update on sos_events
  for each row execute function public.guard_sos();

create or replace function public.respond_to_sos(s uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.is_not_blocked() then return false; end if;
  if not exists (select 1 from sos_events where id = s
                 and status in ('active','responded','escalated')
                 and sender is distinct from auth.uid()) then
    return false;
  end if;
  perform set_config('ym.trusted', '1', true);
  insert into sos_responders(sos, rider) values (s, auth.uid()) on conflict do nothing;
  update sos_events set status = 'responded', updated_at = now()
   where id = s and status = 'active';
  perform set_config('ym.trusted', '', true);
  return true;
end $$;

create or replace function public.close_sos(s uuid, resolved boolean default true) returns boolean
language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  perform set_config('ym.trusted', '1', true);
  update sos_events set
    status = case when resolved then 'resolved' else 'expired' end,
    closed_at = now(), updated_at = now()
  where id = s and sender = auth.uid() and status in ('active','responded','escalated');
  ok := found;
  perform set_config('ym.trusted', '', true);
  return ok;
end $$;

-- ---------- orders: abuse limits + server-forced fields ----------
create or replace function public.guard_order_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() then return new; end if;
  if exists (select 1 from mechanic_orders where rider = new.rider
             and status in ('created','searching','accepted','onTheWay','arrived','inProgress')) then
    raise exception 'rate_limit: order already open';
  end if;
  if (select count(*) from mechanic_orders
      where rider = new.rider and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'rate_limit: too many orders';
  end if;
  new.status := 'searching';
  new.mechanic := null;
  new.price_final := null;
  new.created_at := now();
  return new;
end $$;
drop trigger if exists trg_order_guard_ins on mechanic_orders;
create trigger trg_order_guard_ins before insert on mechanic_orders
  for each row execute function public.guard_order_insert();

-- ---------- mechanics: live position only while online ----------
create or replace function public.mech_clear_pos() returns trigger
language plpgsql as $$
begin
  if old.online and not new.online then
    new.cur_lat := null; new.cur_lng := null; new.cur_at := null;
  end if;
  return new;
end $$;
drop trigger if exists trg_mech_clear_pos on mechanic_profiles;
create trigger trg_mech_clear_pos before update on mechanic_profiles
  for each row execute function public.mech_clear_pos();

-- ---------- reviews: one per order / per tow, rating always consistent ----------
create unique index if not exists reviews_author_order_uq on reviews (author, order_id) where order_id is not null;
create unique index if not exists reviews_author_tow_uq on reviews (author, target_tow) where target_tow is not null;

drop policy if exists "reviews insert own" on reviews;
create policy "reviews insert own" on reviews for insert with check (
  auth.uid() = author and public.is_not_blocked()
  and (target_mechanic is null or exists (
        select 1 from mechanic_orders o
        where o.id = reviews.order_id and o.rider = auth.uid()
          and o.mechanic = reviews.target_mechanic and o.status = 'closed'))
  and (target_mechanic is not null or target_tow is not null));

create or replace function public.on_review() returns trigger
language plpgsql security definer set search_path = public as $$
declare m uuid; t uuid;
begin
  perform set_config('ym.trusted', '1', true);
  m := coalesce(new.target_mechanic, old.target_mechanic);
  t := coalesce(new.target_tow, old.target_tow);
  if m is not null then
    update mechanic_profiles set rating = coalesce((
      select round(avg(stars)::numeric, 2) from reviews where target_mechanic = m), 5.0)
    where id = m;
  end if;
  if t is not null then
    update tow_profiles set rating = coalesce((
      select round(avg(stars)::numeric, 2) from reviews where target_tow = t), 5.0)
    where id = t;
  end if;
  perform set_config('ym.trusted', '', true);
  return null;
end $$;
drop trigger if exists trg_review on reviews;
create trigger trg_review after insert or update or delete on reviews
  for each row execute function public.on_review();

-- complaints are always filed as open
drop policy if exists "complaints insert" on complaints;
create policy "complaints insert" on complaints for insert with check (
  auth.uid() = author and public.is_not_blocked() and coalesce(status, 'open') = 'open');

-- ---------- integrity constraints (NOT VALID: old rows are not re-checked) ----------
do $$
declare c record;
begin
  for c in select * from (values
    ('profiles', 'profiles_role_chk', 'role in (''rider'',''mechanic'',''tow'')'),
    ('profiles', 'profiles_riding_chk', 'riding_type in (''personal'',''courier'',''both'')'),
    ('profiles', 'profiles_lang_chk', 'lang in (''az'',''ru'',''en'')'),
    ('profiles', 'profiles_radius_chk', 'sos_radius_km between 1 and 50'),
    ('profiles', 'profiles_name_chk', 'char_length(name) between 1 and 80'),
    ('profiles', 'profiles_contacts_chk', 'cardinality(emergency_contacts) <= 5'),
    ('bikes', 'bikes_year_chk', 'year between 1900 and 2100'),
    ('sos_events', 'sos_status_chk', 'status in (''active'',''responded'',''resolved'',''expired'',''escalated'')'),
    ('sos_events', 'sos_text_chk', 'char_length(coalesce(comment,'''')) <= 500 and char_length(coalesce(landmark,'''')) <= 200'),
    ('sos_events', 'sos_arrays_chk', 'cardinality(photos) <= 5 and cardinality(problem_ids) <= 8'),
    ('mechanic_orders', 'orders_status_chk', 'status in (''created'',''searching'',''noMechanic'',''accepted'',''onTheWay'',''arrived'',''inProgress'',''completed'',''closed'',''cancelled'',''dispute'')'),
    ('mechanic_orders', 'orders_price_chk', 'price_approx between 0 and 1000 and (price_final is null or price_final between 0 and 5000)'),
    ('mechanic_orders', 'orders_radius_chk', 'radius_km is null or radius_km between 1 and 50'),
    ('mechanic_orders', 'orders_text_chk', 'char_length(coalesce(comment,'''')) <= 500 and char_length(coalesce(cancel_reason,'''')) <= 300'),
    ('mechanic_profiles', 'mech_kind_chk', 'kind in (''mobile'',''garage'',''both'')'),
    ('mechanic_profiles', 'mech_status_chk', 'status in (''unpaid'',''review'',''approved'',''rejected'',''suspended'')'),
    ('mechanic_profiles', 'mech_radius_chk', 'radius_km is null or radius_km between 1 and 50'),
    ('listings', 'listings_price_chk', 'price_azn between 0 and 10000000'),
    ('listings', 'listings_year_chk', 'year is null or year between 1900 and 2100'),
    ('listings', 'listings_mileage_chk', 'mileage is null or mileage between 0 and 10000000'),
    ('listings', 'listings_text_chk', 'char_length(title) <= 120 and char_length(coalesce(description,'''')) <= 4000'),
    ('listings', 'listings_photos_chk', 'cardinality(photos) <= 10'),
    ('complaints', 'complaints_text_chk', 'char_length(coalesce(text,'''')) <= 2000'),
    ('reviews', 'reviews_text_chk', 'char_length(coalesce(text,'''')) <= 1000')
  ) as v(tbl, name, expr) loop
    if not exists (select 1 from pg_constraint where conname = c.name) then
      execute format('alter table public.%I add constraint %I check (%s) not valid', c.tbl, c.name, c.expr);
    end if;
  end loop;
end $$;

-- ---------- storage: own folder only, size + type limits ----------
drop policy if exists "storage auth insert media" on storage.objects;
drop policy if exists "storage auth insert own folder" on storage.objects;
create policy "storage auth insert own folder" on storage.objects for insert with check (
  bucket_id in ('avatars','sos-photos','listings','docs')
  and auth.role() = 'authenticated' and public.is_not_blocked()
  and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "storage docs read" on storage.objects;
create policy "storage docs read" on storage.objects for select using (
  bucket_id = 'docs' and (auth.uid() = owner or public.is_admin()));
update storage.buckets set file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','image/heic']
  where id in ('avatars','sos-photos','listings');
update storage.buckets set file_size_limit = 10485760,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','image/heic','application/pdf']
  where id = 'docs';

-- ---------- indexes ----------
create index if not exists reviews_mech_idx on reviews (target_mechanic, created_at desc);
create index if not exists reviews_tow_idx on reviews (target_tow, created_at desc);
create index if not exists favorites_user_idx on favorites (user_id);
create index if not exists responders_rider_idx on sos_responders (rider);
create index if not exists listings_seller_idx on listings (seller, created_at desc);
create index if not exists bikes_owner_idx on bikes (owner);
create index if not exists complaints_status_idx on complaints (status, created_at desc);
create index if not exists profiles_last_seen_idx on profiles (last_at) where last_at is not null;

-- ---------- push: device tokens ----------
create table if not exists device_tokens (
  token text primary key,
  user_id uuid not null references profiles(id) on delete cascade,
  platform text,
  updated_at timestamptz default now()
);
create index if not exists device_tokens_user_idx on device_tokens (user_id);
alter table device_tokens enable row level security;
drop policy if exists "tokens own" on device_tokens;
create policy "tokens own" on device_tokens
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- A device belongs to whoever signed in last on it.
create or replace function public.register_device(t text, platform text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or t is null or length(t) > 4096 then return; end if;
  insert into device_tokens (token, user_id, platform, updated_at)
  values (t, auth.uid(), left(platform, 16), now())
  on conflict (token) do update set user_id = excluded.user_id,
    platform = excluded.platform, updated_at = now();
end $$;

-- Who should be woken up by a new SOS (service_role only).
drop function if exists public.sos_push_targets(uuid);
create or replace function public.sos_push_targets(s uuid)
returns table (user_id uuid, lang text, dist_km double precision)
language sql stable security definer set search_path = public as $$
  select p.id, p.lang,
         st_distance(st_setsrid(st_makepoint(p.last_lng, p.last_lat), 4326)::geography, e.geom) / 1000.0
  from sos_events e
  join profiles p on p.id <> coalesce(e.sender, '00000000-0000-0000-0000-000000000000'::uuid)
  where e.id = s
    and not p.blocked
    and p.last_at > now() - interval '24 hours'
    and p.last_lat is not null
    and st_dwithin(st_setsrid(st_makepoint(p.last_lng, p.last_lat), 4326)::geography,
                   e.geom, least(coalesce(p.sos_radius_km, 5), 50) * 1000);
$$;

-- Online approved mechanics who can take a new order (service_role only).
create or replace function public.order_push_targets(o uuid)
returns table (user_id uuid, lang text)
language sql stable security definer set search_path = public as $$
  select p.id, p.lang
  from mechanic_orders mo
  join mechanic_profiles mp on mp.online and mp.status = 'approved'
  join profiles p on p.id = mp.owner and not p.blocked
  where mo.id = o
    and mp.owner is distinct from mo.rider
    and mp.cur_lat is not null
    and st_dwithin(st_setsrid(st_makepoint(mp.cur_lng, mp.cur_lat), 4326)::geography,
                   mo.geom, least(coalesce(mp.radius_km, 10), coalesce(mo.radius_km, 10), 50) * 1000);
$$;

-- Webhook → Edge Function `notify`. Configure once (service role / SQL editor):
--   insert into private.config values ('notify_url', 'https://<ref>.supabase.co/functions/v1/notify'),
--                                     ('notify_secret', '<same as NOTIFY_SECRET>')
--   on conflict (key) do update set value = excluded.value;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
create table if not exists private.config (key text primary key, value text not null);

create or replace function public.ym_notify() returns trigger
language plpgsql security definer set search_path = public as $$
declare url text; secret text; g geography;
begin
  -- Notifications must never block an SOS: every failure is swallowed.
  begin
    select value into url from private.config where key = 'notify_url';
    select value into secret from private.config where key = 'notify_secret';
    if url is null or secret is null then return null; end if;
    -- Only status transitions matter (sos_responders has no status column),
    -- plus a wider search radius of an order (new mechanics to wake up).
    if tg_op = 'UPDATE' then
      if (to_jsonb(new)->>'status') is not distinct from (to_jsonb(old)->>'status')
         and (tg_table_name <> 'mechanic_orders'
              or (to_jsonb(new)->>'radius_km') is not distinct from (to_jsonb(old)->>'radius_km')) then
        return null;
      end if;
    end if;
    -- sos_responders has no geom: read it generically, never as new.geom.
    g := (to_jsonb(new)->>'geom')::geography;
    perform net.http_post(
      url := url,
      body := jsonb_build_object('table', tg_table_name, 'op', tg_op,
                                 'record', to_jsonb(new) - 'geom',
                                 'old', case when tg_op = 'UPDATE' then to_jsonb(old) - 'geom' end,
                                 'lat', st_y(g::geometry), 'lng', st_x(g::geometry)),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-ym-secret', secret));
  exception when others then
    raise warning 'ym_notify failed: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists trg_notify_sos on sos_events;
create trigger trg_notify_sos after insert or update on sos_events
  for each row execute function public.ym_notify();
drop trigger if exists trg_notify_resp on sos_responders;
create trigger trg_notify_resp after insert on sos_responders
  for each row execute function public.ym_notify();
drop trigger if exists trg_notify_orders on mechanic_orders;
create trigger trg_notify_orders after insert or update on mechanic_orders
  for each row execute function public.ym_notify();

-- ---------- housekeeping (scheduled below when pg_cron is available) ----------
drop function if exists public.expire_stale();
create or replace function public.expire_stale() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ym.trusted', '1', true);
  update sos_events set status = 'expired', closed_at = now()
   where status in ('active','responded','escalated') and created_at < now() - interval '6 hours';
  update mechanic_orders set status = 'noMechanic'
   where status = 'searching' and created_at < now() - interval '15 minutes';
  update mechanic_profiles set online = false
   where online and (cur_at is null or cur_at < now() - interval '30 minutes');
  delete from device_tokens where updated_at < now() - interval '60 days';
end $$;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('ym-expire', '*/5 * * * *', 'select public.expire_stale()');
  end if;
exception when others then
  raise warning 'pg_cron not scheduled: % (schedule ym-expire manually)', sqlerrm;
end $$;

-- ---------- function privileges ----------
-- SECURITY DEFINER RPCs: signed-in users only. Policy helpers stay callable
-- by every role (they only read auth.uid()). Server-only functions: nobody.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig, p.proname
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef
      and p.proname not in ('is_admin','is_not_blocked','is_sos_responder','is_sos_sender','is_blocked_user')
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    if f.proname in ('expire_stale','handle_new_user','sos_push_targets','order_push_targets','ym_notify','revoke_sessions') then
      execute format('revoke execute on function %s from authenticated', f.sig);
    else
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end $$;

-- ═══════════════════════════════════════════════════════════════════════
-- v4 · username + password accounts (no SMS). Idempotent.
-- Login identity = username (synthetic email <username>@users.yoldashmoto.app).
-- Phone is an optional contact field the user can edit.
-- ═══════════════════════════════════════════════════════════════════════

alter table profiles add column if not exists username text;
alter table profiles alter column phone drop not null;
alter table profiles drop constraint if exists profiles_phone_key;
create unique index if not exists profiles_username_uq on profiles (lower(username));
create index if not exists profiles_phone_idx on profiles (phone);
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'profiles_username_chk') then
    alter table profiles add constraint profiles_username_chk
      check (username is null or username ~ '^[a-z0-9_.]{3,24}$') not valid;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'profiles_phone_chk') then
    alter table profiles add constraint profiles_phone_chk
      check (phone is null or phone ~ '^\+[0-9]{8,15}$') not valid;
  end if;
end $$;

-- Username is the login: only admins may change it. Phone is now a plain
-- contact field (users edit it in their profile).
create or replace function public.guard_profile_privs() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if new.is_admin is distinct from old.is_admin
     or new.blocked is distinct from old.blocked
     or new.username is distinct from old.username then
    raise exception 'forbidden: only admin may change is_admin/blocked/username';
  end if;
  return new;
end $$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  un text := nullif(lower(trim(m->>'username')), '');
  ph text := coalesce(nullif(m->>'phone', ''), nullif(new.phone, ''));
begin
  if un is null and ph is null then return new; end if;
  if ph is not null and left(ph, 1) <> '+' then ph := '+' || ph; end if;
  insert into public.profiles (id, username, name, phone, role, riding_type, lang)
  values (
    new.id, un,
    coalesce(nullif(trim(m->>'name'), ''), un, ph),
    ph,
    case when m->>'role' in ('rider','mechanic','tow') then m->>'role' else 'rider' end,
    case when m->>'riding' in ('personal','courier','both') then m->>'riding' else 'personal' end,
    case when m->>'lang' in ('az','ru','en') then m->>'lang' else 'az' end)
  on conflict do nothing;
  return new;
end $$;

-- Is a username free? (sign-up form hint; the unique index is the guard)
create or replace function public.username_available(u text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists (select 1 from profiles where lower(username) = lower(trim(u)));
$$;
revoke execute on function public.username_available(text) from public;
grant execute on function public.username_available(text) to anon, authenticated;

-- ═══════════════════════════════════════════════════════════════════════
-- v3 · listings: petrol / electric specs (idempotent, safe to re-run)
-- ═══════════════════════════════════════════════════════════════════════
alter table listings add column if not exists engine text not null default 'petrol';
-- electric
alter table listings add column if not exists power_kw numeric;
alter table listings add column if not exists battery_v int;
alter table listings add column if not exists battery_ah int;
alter table listings add column if not exists battery_type text;
alter table listings add column if not exists range_km int;
alter table listings add column if not exists charge_hours numeric;
alter table listings add column if not exists charger_included boolean;
-- petrol (cc is the existing column)
alter table listings add column if not exists fuel_system text;
alter table listings add column if not exists strokes int;
alter table listings add column if not exists gearbox text;
alter table listings add column if not exists power_hp int;
-- both
alter table listings add column if not exists condition text;
alter table listings add column if not exists accident boolean;
alter table listings add column if not exists registered boolean;

-- "Electric" used to be a listing type; it is the engine now.
update listings set engine = 'electric', type = 'scooter', cc = null where type = 'electro';

alter table listings drop constraint if exists listings_specs_check;
alter table listings add constraint listings_specs_check check (
  type in ('moto','moped','scooter')
  and engine in ('petrol','electric')
  and (battery_type is null or battery_type in ('lithium','lifepo4','gel'))
  and (fuel_system is null or fuel_system in ('carb','injector'))
  and (strokes is null or strokes in (2,4))
  and (gearbox is null or gearbox in ('manual','cvt','semi'))
  and (condition is null or condition in ('new','used'))
);
create index if not exists listings_engine_idx on listings (engine);


-- ═══════════════════════════════════════════════════════════════════════
-- v5 · payments: Google Play Billing only (idempotent, safe to re-run)
-- Every purchase is verified by the Edge Function `billing` with the Google
-- Play Developer API and applied here in one transaction. Clients can only
-- read their own billing rows; they can never grant anything themselves.
--
--   Subscriptions (pages):  ym_mechanic_page · ym_tow_page
--     A mechanic / tow page is public while its subscription is live; no
--     admin review (admins only suspend after the fact).
--   One-time (consumable):  ym_listing_vip_7d · ym_listing_vip_30d ·
--     ym_listing_boost (listings), ym_page_top_7d (mechanic / tow page)
-- ═══════════════════════════════════════════════════════════════════════

-- ---------- subscriptions (mirror of Google Play state) ----------
create table if not exists subscriptions (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references profiles(id) on delete cascade,
  kind text not null check (kind in ('mechanic','tow')),
  -- active · grace (renewal failed, Google retries, still public) ·
  -- canceled (auto-renew off, public until paid_until) · on_hold · paused ·
  -- expired · pending (first payment not completed yet)
  status text not null default 'expired',
  product_id text,                    -- ym_mechanic_page | ym_tow_page
  purchase_token text,                -- latest Play token (null: legacy grant)
  order_id text,
  paid_until timestamptz,             -- Play expiryTime
  auto_renew boolean not null default false,
  trial boolean not null default false,
  test boolean not null default false, -- license tester purchase
  created_at timestamptz default now(),
  updated_at timestamptz default now(),
  unique (owner, kind)
);

-- Earlier drafts billed cards through Epoint: drop that, keep paid periods.
drop table if exists billing_payments;
alter table subscriptions add column if not exists product_id text;
alter table subscriptions add column if not exists purchase_token text;
alter table subscriptions add column if not exists order_id text;
alter table subscriptions add column if not exists auto_renew boolean not null default false;
alter table subscriptions add column if not exists trial boolean not null default false;
alter table subscriptions add column if not exists test boolean not null default false;
alter table subscriptions drop constraint if exists subscriptions_status_check;
update subscriptions set trial = true where status = 'trial';
update subscriptions set status = case status
    when 'trial' then 'active' when 'past_due' then 'grace' else 'expired' end
  where status not in ('active','grace','on_hold','paused','canceled','expired','pending');
alter table subscriptions alter column status set default 'expired';
alter table subscriptions add constraint subscriptions_status_check
  check (status in ('active','grace','on_hold','paused','canceled','expired','pending'));
alter table subscriptions
  drop column if exists card_id, drop column if exists card_mask,
  drop column if exists pending_card_id, drop column if exists started_at,
  drop column if exists months_paid, drop column if exists fail_count,
  drop column if exists last_error, drop column if exists cancel_at_period_end;
drop index if exists subs_pending_card_idx;
drop index if exists subs_due_idx;
create index if not exists subs_due_idx on subscriptions (paid_until) where status in ('active','grace','canceled');
create unique index if not exists subs_token_uq on subscriptions (purchase_token) where purchase_token is not null;
drop trigger if exists trg_subs_touch on subscriptions;
create trigger trg_subs_touch before update on subscriptions
  for each row execute function public.touch_updated_at();
delete from app_settings where key = 'billing'; -- prices live in Play Console now

-- ---------- one-time purchases (ledger, one row per Play token) ----------
create table if not exists play_purchases (
  purchase_token text primary key,
  order_id text,
  owner uuid references profiles(id) on delete set null,
  product_id text not null,
  effect text not null check (effect in ('vip','boost','top')),
  target_id uuid,                     -- listing / mechanic page / tow page
  days int not null default 0,
  -- granted · voided (refund / chargeback, effect reversed) ·
  -- refunded (target gone at purchase time, money returned)
  status text not null default 'granted' check (status in ('granted','voided','refunded')),
  test boolean not null default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create index if not exists play_purchases_owner_idx on play_purchases (owner, created_at desc);
create index if not exists play_purchases_target_idx on play_purchases (target_id);
drop trigger if exists trg_play_purchases_touch on play_purchases;
create trigger trg_play_purchases_touch before update on play_purchases
  for each row execute function public.touch_updated_at();

alter table subscriptions enable row level security;
alter table play_purchases enable row level security;
drop policy if exists "subs own read" on subscriptions;
create policy "subs own read" on subscriptions for select using (auth.uid() = owner or public.is_admin());
drop policy if exists "purchases own read" on play_purchases;
create policy "purchases own read" on play_purchases for select using (auth.uid() = owner or public.is_admin());

-- ---------- paid placement columns ----------
-- Listings: VIP (top of the market + badge) until vip_until; a boost lifts
-- the listing to the top of "newest" (sort_at).
alter table listings add column if not exists vip_until timestamptz;
alter table listings add column if not exists bumped_at timestamptz;
do $$
begin
  -- The old admin-only VIP flag becomes 7 days of VIP.
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'listings' and column_name = 'vip') then
    perform set_config('ym.trusted', '1', true);
    execute $q$update listings set vip_until = now() + interval '7 days' where vip and vip_until is null$q$;
    perform set_config('ym.trusted', '', true);
    alter table listings drop column vip;
  end if;
end $$;
alter table listings add column if not exists sort_at timestamptz
  generated always as (coalesce(bumped_at, created_at)) stored;
create index if not exists listings_sort_idx on listings (blocked, sort_at desc);
create index if not exists listings_vip_idx on listings (vip_until) where vip_until is not null;

-- Mechanic / tow pages: "TOP" (first in the directory + badge) until top_until.
alter table mechanic_profiles add column if not exists top_until timestamptz;
alter table tow_profiles add column if not exists top_until timestamptz;

-- ---------- guards: paid fields are server-only ----------
create or replace function public.guard_listing() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.inspected := false; new.blocked := false;
    new.vip_until := null; new.bumped_at := null;
    return new;
  end if;
  if new.inspected is distinct from old.inspected or new.blocked is distinct from old.blocked
     or new.vip_until is distinct from old.vip_until or new.bumped_at is distinct from old.bumped_at then
    raise exception 'forbidden: badges and paid placement are server-managed';
  end if;
  return new;
end $$;

-- Tow pages: admin suspension is separate from `verified` (= public now).
alter table tow_profiles add column if not exists suspended boolean not null default false;

alter table mechanic_profiles drop constraint if exists mech_status_chk;
alter table mechanic_profiles add constraint mech_status_chk
  check (status in ('unpaid','review','approved','rejected','suspended')) not valid;
alter table mechanic_profiles alter column status set default 'unpaid';

-- Is the owner's subscription paying for a public page right now? A few
-- hours of slack cover a late renewal notification (the hourly refresh
-- re-reads Google before anything is hidden).
create or replace function public.billing_live(o uuid, k text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from subscriptions s
    where s.owner = o and s.kind = k
      and s.status in ('active','grace','canceled')
      and s.paid_until + interval '6 hours' > now());
$$;

-- Applies the subscriptions to the owner's pages: opens them (no review) or
-- hides them. Admin decisions (suspended / rejected) always win.
create or replace function public.billing_apply(o uuid) returns void
language plpgsql security definer set search_path = public as $$
declare mech boolean := public.billing_live(o, 'mechanic');
        tow boolean := public.billing_live(o, 'tow');
begin
  if auth.uid() is not null and not public.is_admin() and auth.uid() <> o then
    raise exception 'forbidden';
  end if;
  perform set_config('ym.trusted', '1', true);
  update mechanic_profiles set status = 'approved', status_reason = null
   where owner = o and mech and status in ('unpaid','review');
  update mechanic_profiles set status = 'unpaid', online = false
   where owner = o and not mech and status = 'approved';
  update tow_profiles set verified = (tow and not suspended)
   where owner = o and verified is distinct from (tow and not suspended);
  perform set_config('ym.trusted', '', true); -- not for the rest of the transaction
end $$;

-- New pages open at once when a live subscription already exists
-- (owners still cannot set status / verified / top_until themselves).
create or replace function public.guard_mechanic_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.status := case when public.billing_live(new.owner, 'mechanic') then 'approved' else 'unpaid' end;
    new.rating := 5.0;
    new.orders_done := 0;
    new.top_until := null;
    return new;
  end if;
  if new.status is distinct from old.status then
    raise exception 'forbidden: status is admin-only';
  end if;
  -- Owner edits of a rejected profile put it back behind the subscription.
  if old.status = 'rejected' then
    new.status := case when public.billing_live(new.owner, 'mechanic') then 'approved' else 'unpaid' end;
    new.status_reason := null;
  end if;
  if new.rating is distinct from old.rating or new.orders_done is distinct from old.orders_done then
    raise exception 'forbidden: rating is server-managed';
  end if;
  if new.top_until is distinct from old.top_until then
    raise exception 'forbidden: paid placement is server-managed';
  end if;
  if new.online and new.status <> 'approved' then new.online := false; end if;
  return new;
end $$;

create or replace function public.guard_tow_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.verified := public.billing_live(new.owner, 'tow');
    new.suspended := false;
    new.rating := 5.0;
    new.top_until := null;
    return new;
  end if;
  if new.verified is distinct from old.verified or new.rating is distinct from old.rating
     or new.suspended is distinct from old.suspended or new.top_until is distinct from old.top_until then
    raise exception 'forbidden: verification is admin-only';
  end if;
  return new;
end $$;

-- ---------- grants (service role only, called by `billing`) ----------
-- Records a verified one-time purchase and applies it, once per token.
-- Returns the purchase status: 'granted', or 'refunded' when the target is
-- gone / not the buyer's (the function then refunds the order), or the
-- stored status for a token seen before.
create or replace function public.billing_grant(
  p_token text, p_order text, p_owner uuid, p_product text, p_effect text,
  p_target uuid, p_days int, p_test boolean) returns text
language plpgsql security definer set search_path = public as $$
declare n int := 0; st text;
begin
  insert into play_purchases (purchase_token, order_id, owner, product_id, effect, target_id, days, test)
  values (p_token, p_order, p_owner, p_product, p_effect, p_target, greatest(coalesce(p_days, 0), 0), coalesce(p_test, false))
  on conflict (purchase_token) do nothing;
  if not found then
    select status into st from play_purchases where purchase_token = p_token;
    return st;
  end if;

  perform set_config('ym.trusted', '1', true);
  if p_effect = 'vip' then
    update listings
       set vip_until = greatest(coalesce(vip_until, now()), now()) + make_interval(days => p_days),
           bumped_at = now()
     where id = p_target and seller = p_owner and not blocked;
    get diagnostics n = row_count;
  elsif p_effect = 'boost' then
    update listings set bumped_at = now()
     where id = p_target and seller = p_owner and not blocked;
    get diagnostics n = row_count;
  elsif p_effect = 'top' then
    update mechanic_profiles
       set top_until = greatest(coalesce(top_until, now()), now()) + make_interval(days => p_days)
     where id = p_target and owner = p_owner;
    get diagnostics n = row_count;
    if n = 0 then
      update tow_profiles
         set top_until = greatest(coalesce(top_until, now()), now()) + make_interval(days => p_days)
       where id = p_target and owner = p_owner;
      get diagnostics n = row_count;
    end if;
  end if;
  perform set_config('ym.trusted', '', true);

  if n = 0 then
    update play_purchases set status = 'refunded' where purchase_token = p_token;
    return 'refunded';
  end if;
  return 'granted';
end $$;

-- Refund / chargeback of a one-time purchase: the paid time is taken back.
create or replace function public.billing_void(p_token text) returns void
language plpgsql security definer set search_path = public as $$
declare r play_purchases;
begin
  update play_purchases set status = 'voided'
   where purchase_token = p_token and status = 'granted'
  returning * into r;
  if not found or r.days <= 0 then return; end if;
  perform set_config('ym.trusted', '1', true);
  if r.effect = 'vip' then
    update listings set vip_until = nullif(greatest(vip_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and vip_until is not null;
  elsif r.effect = 'top' then
    update mechanic_profiles set top_until = nullif(greatest(top_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and top_until is not null;
    update tow_profiles set top_until = nullif(greatest(top_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and top_until is not null;
  end if;
  perform set_config('ym.trusted', '', true);
end $$;

-- Pages that were public before subscriptions existed get 30 days to
-- subscribe in the app (legacy rows: no Play token, hidden afterwards).
do $$
begin
  if not exists (select 1 from subscriptions) then
    insert into subscriptions (owner, kind, status, trial, paid_until)
    select distinct owner, 'mechanic', 'active', true, now() + interval '30 days'
      from mechanic_profiles where status = 'approved' and owner is not null
    on conflict do nothing;
    insert into subscriptions (owner, kind, status, trial, paid_until)
    select distinct owner, 'tow', 'active', true, now() + interval '30 days'
      from tow_profiles where verified and owner is not null
    on conflict do nothing;
  end if;
  perform set_config('ym.trusted', '1', true);
  update mechanic_profiles set status = 'unpaid' where status = 'review';
  perform set_config('ym.trusted', '', true);
end $$;

create or replace function public.admin_stats() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return json_build_object(
    'users', (select count(*) from profiles),
    'sos24', (select count(*) from sos_events where created_at > now() - interval '24 hours'),
    'orders24', (select count(*) from mechanic_orders where created_at > now() - interval '24 hours'),
    'online', (select count(*) from mechanic_profiles where online and status = 'approved'),
    'paying', (select count(*) from subscriptions
               where status in ('active','canceled') and not trial and not test and paid_until > now()),
    'trial', (select count(*) from subscriptions where status = 'active' and trial and paid_until > now()),
    'payIssue', (select count(*) from subscriptions where status in ('grace','on_hold')),
    'vip', (select count(*) from listings where vip_until > now() and not blocked),
    'sales30', (select count(*) from play_purchases
                where status = 'granted' and not test and created_at > now() - interval '30 days'),
    'refunds30', (select count(*) from play_purchases
                  where status <> 'granted' and created_at > now() - interval '30 days'),
    'complaints', (select count(*) from complaints where status = 'open'));
end $$;

-- Hourly: pg_cron → Edge Function `billing` re-reads subscriptions that are
-- about to lapse (in case a Google notification was missed).
-- Configure once:  insert into private.config values
--   ('billing_url', 'https://<ref>.supabase.co/functions/v1/billing')
--   on conflict (key) do update set value = excluded.value;
-- (the secret is the same notify_secret / NOTIFY_SECRET).
create or replace function public.billing_tick() returns void
language plpgsql security definer set search_path = public as $$
declare url text; secret text;
begin
  select value into url from private.config where key = 'billing_url';
  select value into secret from private.config where key = 'notify_secret';
  if url is null or secret is null then
    raise warning 'billing_tick: private.config billing_url / notify_secret not set';
    return;
  end if;
  perform net.http_post(
    url := url,
    body := jsonb_build_object('action', 'refresh'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-ym-secret', secret));
end $$;

revoke execute on function public.billing_tick() from public, anon, authenticated;
revoke execute on function public.billing_grant(text, text, uuid, text, text, uuid, int, boolean) from public, anon, authenticated;
revoke execute on function public.billing_void(text) from public, anon, authenticated;
revoke execute on function public.billing_live(uuid, text) from public, anon;
grant execute on function public.billing_live(uuid, text) to authenticated;
revoke execute on function public.billing_apply(uuid) from public, anon;
grant execute on function public.billing_apply(uuid) to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ym-billing', '7 * * * *', 'select public.billing_tick()');
  end if;
exception when others then
  raise warning 'pg_cron not scheduled: % (schedule ym-billing manually)', sqlerrm;
end $$;

-- ═══════════════════════════════════════════════════════════════════════
-- v6 · fixes (idempotent, safe to re-run)
-- ═══════════════════════════════════════════════════════════════════════

-- ---------- blocked users: their public content disappears ----------
-- Policy helper (reversible: unblocking brings everything back).
create or replace function public.is_blocked_user(u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = u and blocked = true);
$$;
revoke execute on function public.is_blocked_user(uuid) from public;
grant execute on function public.is_blocked_user(uuid) to anon, authenticated, service_role;

drop policy if exists "listings public" on listings;
create policy "listings public" on listings
  for select using ((blocked = false and not public.is_blocked_user(seller))
                    or auth.uid() = seller or public.is_admin());
drop policy if exists "public read approved mechanics" on mechanic_profiles;
create policy "public read approved mechanics" on mechanic_profiles
  for select using (status = 'approved' and not public.is_blocked_user(owner));
drop policy if exists "public read verified tow" on tow_profiles;
create policy "public read verified tow" on tow_profiles
  for select using (verified = true and not public.is_blocked_user(owner));

-- ---------- one mechanic page / one tow page per account ----------
do $$
begin
  if not exists (select 1 from mechanic_profiles where owner is not null group by owner having count(*) > 1) then
    create unique index if not exists mech_owner_uq on mechanic_profiles (owner);
  else
    raise warning 'mechanic_profiles has duplicate owners: unique index skipped (merge them, then re-run)';
  end if;
  if not exists (select 1 from tow_profiles where owner is not null group by owner having count(*) > 1) then
    create unique index if not exists tow_owner_uq on tow_profiles (owner);
  else
    raise warning 'tow_profiles has duplicate owners: unique index skipped (merge them, then re-run)';
  end if;
end $$;

-- ---------- password reset by support ends every session (service role only) ----------
create or replace function public.revoke_sessions(u uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from auth.refresh_tokens where user_id = u::text;
  delete from auth.sessions where user_id = u;
end $$;
revoke execute on function public.revoke_sessions(uuid) from public, anon, authenticated;
grant execute on function public.revoke_sessions(uuid) to service_role;

-- ═══════════════════════════════════════════════════════════════════════
-- v7 · free mode (closed testing: every paid feature is free)
-- ═══════════════════════════════════════════════════════════════════════

-- app_settings('free_mode') = {"on": true} opens every mechanic / tow page
-- without a subscription; the app hides payments. Switching it off hides
-- the pages that have no live subscription again:
--   update app_settings set value = '{"on": false}' where key = 'free_mode';
insert into app_settings(key,value) values ('free_mode','{"on": true}')
on conflict (key) do nothing;

create or replace function public.free_mode() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select (value->>'on')::boolean from app_settings where key = 'free_mode'), false);
$$;
revoke execute on function public.free_mode() from public;
grant execute on function public.free_mode() to anon, authenticated, service_role;

create or replace function public.billing_live(o uuid, k text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.free_mode() or exists (
    select 1 from subscriptions s
    where s.owner = o and s.kind = k
      and s.status in ('active','grace','canceled')
      and s.paid_until + interval '6 hours' > now());
$$;

-- Flipping the switch re-applies billing to every page owner at once.
create or replace function public.free_mode_apply() returns trigger
language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  if new.key <> 'free_mode' or (tg_op = 'UPDATE' and new.value is not distinct from old.value) then
    return new;
  end if;
  for o in select owner from mechanic_profiles where owner is not null
           union select owner from tow_profiles where owner is not null loop
    perform public.billing_apply(o);
  end loop;
  return new;
end $$;
revoke execute on function public.free_mode_apply() from public, anon, authenticated;

drop trigger if exists trg_free_mode on app_settings;
create trigger trg_free_mode after insert or update on app_settings
  for each row execute function public.free_mode_apply();

-- Pages saved before this section ran open now (no-op when free mode is off).
do $$
declare o uuid;
begin
  if public.free_mode() then
    for o in select owner from mechanic_profiles where owner is not null
             union select owner from tow_profiles where owner is not null loop
      perform public.billing_apply(o);
    end loop;
  end if;
end $$;

-- ═══════════════════════════════════════════════════════════════════════
-- v8 · one mechanic + one tow per SOS, instant "order taken", chats
--      (SOS / order / listing / support), listing comments
-- ═══════════════════════════════════════════════════════════════════════

-- ---------- SOS: a single mechanic and a single tow truck ----------
-- Riders may all come; a mechanic (approved page) or tow operator (public
-- page) takes the slot of its kind, and the SOS leaves the feed of the others.
alter table sos_events add column if not exists mech_taken uuid references profiles(id) on delete set null;
alter table sos_events add column if not exists tow_taken uuid references profiles(id) on delete set null;
alter table sos_responders add column if not exists kind text not null default 'rider';
alter table sos_responders drop constraint if exists sos_responders_kind_chk;
alter table sos_responders add constraint sos_responders_kind_chk check (kind in ('rider','mechanic','tow'));

create or replace function public.guard_sos() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    if (select count(*) from sos_events
        where sender = new.sender and created_at > now() - interval '1 hour') >= 5 then
      raise exception 'rate_limit: too many SOS';
    end if;
    new.status := 'active';
    new.created_at := now();
    new.closed_at := null;
    new.mech_taken := null;
    new.tow_taken := null;
    -- One open SOS per rider: a new one (e.g. crash) supersedes the old.
    perform set_config('ym.trusted', '1', true);
    update sos_events set status = 'expired', closed_at = now()
     where sender = new.sender and status in ('active','responded','escalated');
    perform set_config('ym.trusted', '', true);
    return new;
  end if;
  if new.sender is distinct from old.sender or new.geom is distinct from old.geom
     or new.created_at is distinct from old.created_at
     or new.status is distinct from old.status or new.auto is distinct from old.auto
     or new.mech_taken is distinct from old.mech_taken or new.tow_taken is distinct from old.tow_taken then
    raise exception 'forbidden: use close_sos';
  end if;
  return new;
end $$;

-- What the caller comes as: 'mechanic' (approved page), 'tow' (public page), 'rider'.
create or replace function public.helper_kind() returns text
language sql stable security definer set search_path = public as $$
  select case
    when exists (select 1 from mechanic_profiles where owner = auth.uid() and status = 'approved') then 'mechanic'
    when exists (select 1 from tow_profiles where owner = auth.uid() and verified and not suspended) then 'tow'
    else 'rider' end;
$$;

-- 'ok' | 'closed' | 'taken' (another mechanic / tow is already coming).
create or replace function public.sos_respond(s uuid) returns text
language plpgsql security definer set search_path = public as $$
declare k text := public.helper_kind(); taken uuid;
begin
  if auth.uid() is null or not public.is_not_blocked() then return 'closed'; end if;
  select case k when 'mechanic' then mech_taken when 'tow' then tow_taken end into taken
    from sos_events
   where id = s and status in ('active','responded','escalated') and sender is distinct from auth.uid()
   for update;
  if not found then return 'closed'; end if;
  if taken is not null and taken <> auth.uid() then return 'taken'; end if;
  perform set_config('ym.trusted', '1', true);
  insert into sos_responders(sos, rider, kind) values (s, auth.uid(), k)
  on conflict (sos, rider) do update set kind = excluded.kind;
  update sos_events set status = case when status = 'active' then 'responded' else status end,
         mech_taken = case when k = 'mechanic' then auth.uid() else mech_taken end,
         tow_taken = case when k = 'tow' then auth.uid() else tow_taken end,
         updated_at = now()
   where id = s;
  perform set_config('ym.trusted', '', true);
  return 'ok';
end $$;

-- Older apps call respond_to_sos: same rules, boolean answer.
create or replace function public.respond_to_sos(s uuid) returns boolean
language sql security definer set search_path = public as $$
  select public.sos_respond(s) = 'ok';
$$;

-- "Can't come" frees the slot for the next mechanic / tow.
create or replace function public.sos_responder_left() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ym.trusted', '1', true);
  update sos_events set mech_taken = null, updated_at = now() where id = old.sos and mech_taken = old.rider;
  update sos_events set tow_taken = null, updated_at = now() where id = old.sos and tow_taken = old.rider;
  perform set_config('ym.trusted', '', true);
  return null;
end $$;
drop trigger if exists trg_sos_responder_left on sos_responders;
create trigger trg_sos_responder_left after delete on sos_responders
  for each row execute function public.sos_responder_left();

drop function if exists public.nearby_sos(double precision, double precision, double precision);
create function public.nearby_sos(lat double precision, lng double precision, km double precision)
returns table (
  id uuid, sender uuid, problem_id text, problem_ids text[], comment text, landmark text,
  can_move boolean, photos text[], status text, created_at timestamptz,
  lat double precision, lng double precision, dist_km double precision, responders int,
  mech_taken uuid, tow_taken uuid)
language sql stable security definer set search_path = public as $$
  select s.id, s.sender, s.problem_id, s.problem_ids, s.comment, s.landmark,
         s.can_move, s.photos, s.status, s.created_at,
         st_y(s.geom::geometry), st_x(s.geom::geometry),
         st_distance(s.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography) / 1000.0,
         (select count(*)::int from sos_responders r where r.sos = s.id),
         s.mech_taken, s.tow_taken
  from sos_events s
  where auth.role() = 'authenticated'
    and s.status in ('active','responded','escalated')
    and s.created_at > now() - interval '12 hours'
    and s.sender is distinct from auth.uid()
    and st_dwithin(s.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography, least(km, 50) * 1000)
  order by s.created_at desc
  limit 100;
$$;

-- Responders of MY SOS, now with who they are (chat + mechanic / tow badge).
drop function if exists public.sos_responders_list(uuid);
create function public.sos_responders_list(s uuid)
returns table (id uuid, name text, phone text, kind text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.phone, r.kind, r.created_at
  from sos_responders r
  join sos_events e on e.id = r.sos
  join profiles p on p.id = r.rider
  where r.sos = s and e.sender = auth.uid()
  order by r.created_at;
$$;

-- ---------- orders: "taken" reaches every mechanic at once ----------
-- A claimed order is invisible to other mechanics (RLS), so Realtime never
-- tells them; this tiny table does.
create table if not exists orders_taken (
  id uuid primary key, at timestamptz not null default now()
);
alter table orders_taken enable row level security;
drop policy if exists "orders taken mechanics" on orders_taken;
create policy "orders taken mechanics" on orders_taken for select using (
  exists (select 1 from mechanic_profiles mp where mp.owner = auth.uid() and mp.status = 'approved'));

create or replace function public.order_taken_mark() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'searching' and new.status is distinct from 'searching' then
    insert into orders_taken(id) values (new.id) on conflict (id) do update set at = now();
    delete from orders_taken where at < now() - interval '1 day';
  end if;
  return null;
end $$;
drop trigger if exists trg_order_taken on mechanic_orders;
create trigger trg_order_taken after update on mechanic_orders
  for each row execute function public.order_taken_mark();

-- ---------- chats ----------
-- kind: sos (sender ↔ responder) · order (rider ↔ mechanic) ·
-- listing (buyer ↔ seller) · support (user ↔ admins, b is null).
create table if not exists chats (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('sos','order','listing','support')),
  ref_id uuid,
  a uuid not null references profiles(id) on delete cascade,
  b uuid references profiles(id) on delete cascade,
  last_text text, last_at timestamptz not null default now(), last_sender uuid,
  created_at timestamptz not null default now()
);
create unique index if not exists chats_pair_uq on chats
  (kind, coalesce(ref_id, '00000000-0000-0000-0000-000000000000'::uuid), a,
   coalesce(b, '00000000-0000-0000-0000-000000000000'::uuid));
create index if not exists chats_a_idx on chats (a, last_at desc);
create index if not exists chats_b_idx on chats (b, last_at desc);
create index if not exists chats_support_idx on chats (last_at desc) where kind = 'support';

create table if not exists chat_messages (
  id bigint generated always as identity primary key,
  chat uuid not null references chats(id) on delete cascade,
  sender uuid references profiles(id) on delete set null,
  text text not null check (char_length(text) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists chat_messages_chat_idx on chat_messages (chat, id desc);

create or replace function public.is_chat_member(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from chats where id = c
                 and (auth.uid() in (a, b) or (kind = 'support' and public.is_admin())));
$$;
revoke execute on function public.is_chat_member(uuid) from public;
grant execute on function public.is_chat_member(uuid) to anon, authenticated, service_role;

alter table chats enable row level security;
alter table chat_messages enable row level security;
drop policy if exists "chats members read" on chats;
create policy "chats members read" on chats for select using (public.is_chat_member(id));
drop policy if exists "chat messages read" on chat_messages;
create policy "chat messages read" on chat_messages for select using (public.is_chat_member(chat));
drop policy if exists "chat messages send" on chat_messages;
create policy "chat messages send" on chat_messages for insert with check (
  sender = auth.uid() and public.is_not_blocked() and public.is_chat_member(chat));

create or replace function public.guard_chat_message() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from chat_messages
      where sender = new.sender and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'rate_limit: too many messages';
  end if;
  new.created_at := now();
  update chats set last_text = left(new.text, 120), last_at = now(), last_sender = new.sender
   where id = new.chat;
  return new;
end $$;
drop trigger if exists trg_chat_message_guard on chat_messages;
create trigger trg_chat_message_guard before insert on chat_messages
  for each row execute function public.guard_chat_message();

-- Finds or creates the chat; checks that the two people really are linked.
-- [other]: for the SOS sender, which responder to talk to.
create or replace function public.open_chat(k text, ref uuid default null, other uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); peer uuid; x uuid; y uuid; cid uuid;
begin
  if me is null or not public.is_not_blocked() then raise exception 'forbidden'; end if;
  if k = 'support' then
    peer := null;
  elsif k = 'sos' then
    if exists (select 1 from sos_events where id = ref and sender = me) then
      if not exists (select 1 from sos_responders where sos = ref and rider = other) then
        raise exception 'forbidden';
      end if;
      peer := other;
    elsif exists (select 1 from sos_responders where sos = ref and rider = me) then
      select sender into peer from sos_events where id = ref;
    end if;
  elsif k = 'order' then
    select case when o.rider = me then mp.owner when mp.owner = me then o.rider end into peer
      from mechanic_orders o join mechanic_profiles mp on mp.id = o.mechanic
     where o.id = ref;
  elsif k = 'listing' then
    select seller into peer from listings
     where id = ref and seller <> me and not blocked and not public.is_blocked_user(seller);
  else
    raise exception 'bad kind';
  end if;
  if k <> 'support' and (peer is null or peer = me) then raise exception 'forbidden'; end if;
  -- Listing: a = buyer, b = seller. Others: ordered pair (either side opens it).
  if k = 'listing' or k = 'support' then x := me; y := peer;
  else x := least(me, peer); y := greatest(me, peer); end if;
  select id into cid from chats
   where kind = k and coalesce(ref_id, '00000000-0000-0000-0000-000000000000'::uuid)
                    = coalesce(ref, '00000000-0000-0000-0000-000000000000'::uuid)
     and a = x and b is not distinct from y;
  if cid is null then
    insert into chats(kind, ref_id, a, b) values (k, case when k = 'support' then null else ref end, x, y)
    on conflict do nothing returning id into cid;
    if cid is null then
      select id into cid from chats
       where kind = k and coalesce(ref_id, '00000000-0000-0000-0000-000000000000'::uuid)
                        = coalesce(case when k = 'support' then null else ref end, '00000000-0000-0000-0000-000000000000'::uuid)
         and a = x and b is not distinct from y;
    end if;
  end if;
  return cid;
end $$;

-- My chats (support chats of everyone for admins with all=true), with the peer's name.
create or replace function public.my_chats(support_inbox boolean default false)
returns table (id uuid, kind text, ref_id uuid, peer uuid, peer_name text,
               last_text text, last_at timestamptz, last_sender uuid)
language sql stable security definer set search_path = public as $$
  select c.id, c.kind, c.ref_id,
         case when c.kind = 'support' and support_inbox then c.a
              when c.a = auth.uid() then c.b else c.a end,
         case when c.kind = 'support' and support_inbox then pa.name
              when c.a = auth.uid() then pb.name else pa.name end,
         c.last_text, c.last_at, c.last_sender
  from chats c
  left join profiles pa on pa.id = c.a
  left join profiles pb on pb.id = c.b
  where (case when support_inbox then c.kind = 'support' and public.is_admin()
              else auth.uid() in (c.a, c.b) end)
    and (c.last_sender is not null or c.kind = 'support' and not support_inbox)
  order by c.last_at desc
  limit 200;
$$;

-- ---------- listing comments (public questions under an ad) ----------
create table if not exists listing_comments (
  id uuid primary key default gen_random_uuid(),
  listing uuid not null references listings(id) on delete cascade,
  author uuid references profiles(id) on delete set null,
  text text not null check (char_length(text) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists listing_comments_idx on listing_comments (listing, created_at);
alter table listing_comments enable row level security;
drop policy if exists "listing comments read" on listing_comments;
create policy "listing comments read" on listing_comments for select using (
  exists (select 1 from listings l where l.id = listing) and not public.is_blocked_user(author));
drop policy if exists "listing comments write" on listing_comments;
create policy "listing comments write" on listing_comments for insert with check (
  author = auth.uid() and public.is_not_blocked()
  and exists (select 1 from listings l where l.id = listing and not l.blocked));
drop policy if exists "listing comments delete" on listing_comments;
create policy "listing comments delete" on listing_comments for delete using (
  author = auth.uid() or public.is_admin()
  or exists (select 1 from listings l where l.id = listing and l.seller = auth.uid()));

create or replace function public.guard_listing_comment() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from listing_comments
      where author = new.author and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'rate_limit: too many comments';
  end if;
  new.created_at := now();
  return new;
end $$;
drop trigger if exists trg_listing_comment_guard on listing_comments;
create trigger trg_listing_comment_guard before insert on listing_comments
  for each row execute function public.guard_listing_comment();

-- Comments with author names (profiles are private).
create or replace function public.listing_comments_of(l uuid)
returns table (id uuid, author uuid, author_name text, text text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.id, c.author, p.name, c.text, c.created_at
  from listing_comments c
  join listings li on li.id = c.listing
  left join profiles p on p.id = c.author
  where c.listing = l
    and ((not li.blocked and not public.is_blocked_user(li.seller)) or li.seller = auth.uid() or public.is_admin())
    and not public.is_blocked_user(c.author)
  order by c.created_at
  limit 300;
$$;

-- ---------- push for new messages / comments ----------
drop trigger if exists trg_notify_chat on chat_messages;
create trigger trg_notify_chat after insert on chat_messages
  for each row execute function public.ym_notify();
drop trigger if exists trg_notify_comment on listing_comments;
create trigger trg_notify_comment after insert on listing_comments
  for each row execute function public.ym_notify();

-- Realtime for the new tables.
do $$
declare t text;
begin
  foreach t in array array['chat_messages','orders_taken'] loop
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
       and not exists (select 1 from pg_publication_tables
                       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Privileges of the v8 functions.
revoke execute on function public.helper_kind() from public, anon;
grant execute on function public.helper_kind() to authenticated;
revoke execute on function public.sos_respond(uuid) from public, anon;
grant execute on function public.sos_respond(uuid) to authenticated;
revoke execute on function public.respond_to_sos(uuid) from public, anon;
grant execute on function public.respond_to_sos(uuid) to authenticated;
revoke execute on function public.nearby_sos(double precision, double precision, double precision) from public, anon;
grant execute on function public.nearby_sos(double precision, double precision, double precision) to authenticated;
revoke execute on function public.sos_responders_list(uuid) from public, anon;
grant execute on function public.sos_responders_list(uuid) to authenticated;
revoke execute on function public.open_chat(text, uuid, uuid) from public, anon;
grant execute on function public.open_chat(text, uuid, uuid) to authenticated;
revoke execute on function public.my_chats(boolean) from public, anon;
grant execute on function public.my_chats(boolean) to authenticated;
revoke execute on function public.listing_comments_of(uuid) from public;
grant execute on function public.listing_comments_of(uuid) to anon, authenticated;
revoke execute on function public.sos_responder_left() from public, anon, authenticated;
revoke execute on function public.order_taken_mark() from public, anon, authenticated;
revoke execute on function public.guard_chat_message() from public, anon, authenticated;
revoke execute on function public.guard_listing_comment() from public, anon, authenticated;

-- ═══════════════════════════════════════════════════════════════════════
-- v9 · engine types instead of repair categories, mechanic calls go to
--      mechanics on call only, 30-day listing boost, forum
--      (idempotent, safe to re-run)
-- ═══════════════════════════════════════════════════════════════════════

-- ---------- engine types ----------
-- SOS, mechanic calls and mechanic pages only say what powers the bike:
-- problem_id / problem_ids = 'petrol' | 'electric' ('accident' = crash
-- detection); mechanic_profiles.services ⊆ {'petrol','electric'}.
-- Old rows keep their categories (history); pages without an engine type
-- serve both until edited.
insert into problem_types(id,az,ru,en) values
 ('petrol','Benzinli','Бензиновый','Petrol'),
 ('electric','Elektrikli','Электрический','Electric')
on conflict (id) do nothing;

-- Does a mechanic with [services] work on [engine]?
create or replace function public.mech_serves(services text[], engine text) returns boolean
language sql immutable set search_path = public as $$
  select engine is null or engine not in ('petrol','electric')
      or not (coalesce(services, '{}') && array['petrol','electric'])
      or engine = any(services);
$$;
grant execute on function public.mech_serves(text[], text) to anon, authenticated, service_role;

-- ---------- calls: "don't want to ride to a workshop? call a mechanic" ----------
-- Workshops (kind = 'garage') are ridden to; a call reaches only mechanics
-- on call (mobile / both), online, serving the bike's engine.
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
  join mechanic_profiles mp on mp.owner = auth.uid() and mp.status = 'approved'
  where public.is_not_blocked()
    and mp.kind in ('mobile','both')
    and public.mech_serves(coalesce(mp.services, '{}') || coalesce(mp.specs, '{}'), o.problem_id)
    and o.status = 'searching' and o.mechanic is null
    and o.rider is distinct from auth.uid()
    and o.created_at > now() - interval '2 hours'
    and st_dwithin(o.geom, st_setsrid(st_makepoint(lng, lat), 4326)::geography,
                   least(km, coalesce(o.radius_km, 10), 50) * 1000)
  order by o.created_at desc
  limit 50;
$$;

create or replace function public.order_push_targets(o uuid)
returns table (user_id uuid, lang text)
language sql stable security definer set search_path = public as $$
  select p.id, p.lang
  from mechanic_orders mo
  join mechanic_profiles mp on mp.online and mp.status = 'approved' and mp.kind in ('mobile','both')
  join profiles p on p.id = mp.owner and not p.blocked
  where mo.id = o
    and mp.owner is distinct from mo.rider
    and public.mech_serves(coalesce(mp.services, '{}') || coalesce(mp.specs, '{}'), mo.problem_id)
    and mp.cur_lat is not null
    and st_dwithin(st_setsrid(st_makepoint(mp.cur_lng, mp.cur_lat), 4326)::geography,
                   mo.geom, least(coalesce(mp.radius_km, 10), coalesce(mo.radius_km, 10), 50) * 1000);
$$;

create or replace function public.claim_order(o uuid, m uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  if not public.is_not_blocked() then return false; end if;
  if not exists (select 1 from mechanic_profiles mp join mechanic_orders mo on mo.id = o
                 where mp.id = m and mp.owner = auth.uid() and mp.status = 'approved'
                   and mp.kind in ('mobile','both')
                   and public.mech_serves(coalesce(mp.services, '{}') || coalesce(mp.specs, '{}'), mo.problem_id)) then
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
  ok := found;
  perform set_config('ym.trusted', '', true);
  return ok;
end $$;

-- Workshops are never "online" for calls.
create or replace function public.guard_mechanic_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.status := case when public.billing_live(new.owner, 'mechanic') then 'approved' else 'unpaid' end;
    new.rating := 5.0;
    new.orders_done := 0;
    new.top_until := null;
    if new.kind = 'garage' then new.online := false; end if;
    return new;
  end if;
  if new.status is distinct from old.status then
    raise exception 'forbidden: status is admin-only';
  end if;
  -- Owner edits of a rejected profile put it back behind the subscription.
  if old.status = 'rejected' then
    new.status := case when public.billing_live(new.owner, 'mechanic') then 'approved' else 'unpaid' end;
    new.status_reason := null;
  end if;
  if new.rating is distinct from old.rating or new.orders_done is distinct from old.orders_done then
    raise exception 'forbidden: rating is server-managed';
  end if;
  if new.top_until is distinct from old.top_until then
    raise exception 'forbidden: paid placement is server-managed';
  end if;
  if new.online and (new.status <> 'approved' or new.kind = 'garage') then new.online := false; end if;
  return new;
end $$;

-- ---------- listing boost: 30 days above the regular feed ----------
-- ym_listing_boost (1 ₼ in Play Console) now lasts 30 days; buying again
-- adds 30 more. VIP stays above boosted listings.
alter table listings add column if not exists boost_until timestamptz;
create index if not exists listings_boost_idx on listings (boost_until) where boost_until is not null;

create or replace function public.guard_listing() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    new.inspected := false; new.blocked := false;
    new.vip_until := null; new.boost_until := null; new.bumped_at := null;
    return new;
  end if;
  if new.inspected is distinct from old.inspected or new.blocked is distinct from old.blocked
     or new.vip_until is distinct from old.vip_until or new.boost_until is distinct from old.boost_until
     or new.bumped_at is distinct from old.bumped_at then
    raise exception 'forbidden: badges and paid placement are server-managed';
  end if;
  return new;
end $$;

create or replace function public.billing_grant(
  p_token text, p_order text, p_owner uuid, p_product text, p_effect text,
  p_target uuid, p_days int, p_test boolean) returns text
language plpgsql security definer set search_path = public as $$
declare n int := 0; st text;
        -- A billing function deployed before v9 sends 0 days for a boost.
        d int := case when p_effect = 'boost' and coalesce(p_days, 0) <= 0 then 30
                      else greatest(coalesce(p_days, 0), 0) end;
begin
  insert into play_purchases (purchase_token, order_id, owner, product_id, effect, target_id, days, test)
  values (p_token, p_order, p_owner, p_product, p_effect, p_target, d, coalesce(p_test, false))
  on conflict (purchase_token) do nothing;
  if not found then
    select status into st from play_purchases where purchase_token = p_token;
    return st;
  end if;

  perform set_config('ym.trusted', '1', true);
  if p_effect = 'vip' then
    update listings
       set vip_until = greatest(coalesce(vip_until, now()), now()) + make_interval(days => d),
           bumped_at = now()
     where id = p_target and seller = p_owner and not blocked;
    get diagnostics n = row_count;
  elsif p_effect = 'boost' then
    update listings
       set boost_until = greatest(coalesce(boost_until, now()), now()) + make_interval(days => d),
           bumped_at = now()
     where id = p_target and seller = p_owner and not blocked;
    get diagnostics n = row_count;
  elsif p_effect = 'top' then
    update mechanic_profiles
       set top_until = greatest(coalesce(top_until, now()), now()) + make_interval(days => d)
     where id = p_target and owner = p_owner;
    get diagnostics n = row_count;
    if n = 0 then
      update tow_profiles
         set top_until = greatest(coalesce(top_until, now()), now()) + make_interval(days => d)
       where id = p_target and owner = p_owner;
      get diagnostics n = row_count;
    end if;
  end if;
  perform set_config('ym.trusted', '', true);

  if n = 0 then
    update play_purchases set status = 'refunded' where purchase_token = p_token;
    return 'refunded';
  end if;
  return 'granted';
end $$;

create or replace function public.billing_void(p_token text) returns void
language plpgsql security definer set search_path = public as $$
declare r play_purchases;
begin
  update play_purchases set status = 'voided'
   where purchase_token = p_token and status = 'granted'
  returning * into r;
  if not found or r.days <= 0 then return; end if;
  perform set_config('ym.trusted', '1', true);
  if r.effect = 'vip' then
    update listings set vip_until = nullif(greatest(vip_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and vip_until is not null;
  elsif r.effect = 'boost' then
    update listings set boost_until = nullif(greatest(boost_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and boost_until is not null;
  elsif r.effect = 'top' then
    update mechanic_profiles set top_until = nullif(greatest(top_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and top_until is not null;
    update tow_profiles set top_until = nullif(greatest(top_until - make_interval(days => r.days), now()), now())
     where id = r.target_id and top_until is not null;
  end if;
  perform set_config('ym.trusted', '', true);
end $$;
revoke execute on function public.billing_grant(text, text, uuid, text, text, uuid, int, boolean) from public, anon, authenticated;
revoke execute on function public.billing_void(text) from public, anon, authenticated;

-- ---------- forum ----------
-- Riders ask, mechanics (approved page = "usta" badge) and riders answer.
-- One level of replies; the author marks the best answer; ▲▼ votes.
create table if not exists forum_posts (
  id uuid primary key default gen_random_uuid(),
  author uuid references profiles(id) on delete set null,
  cat text not null check (cat in ('repair','parts','route','question','other')),
  title text not null check (char_length(title) between 5 and 90),
  body text not null default '' check (char_length(body) <= 1000),
  bike text check (char_length(coalesce(bike, '')) <= 40),
  photos text[] not null default '{}' check (cardinality(photos) <= 3),
  best_reply uuid,
  votes int not null default 0,
  replies int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists forum_posts_new_idx on forum_posts (created_at desc);
create index if not exists forum_posts_top_idx on forum_posts (votes desc, created_at desc);
create index if not exists forum_posts_author_idx on forum_posts (author, created_at desc);

create table if not exists forum_replies (
  id uuid primary key default gen_random_uuid(),
  post uuid not null references forum_posts(id) on delete cascade,
  parent uuid references forum_replies(id) on delete cascade,
  author uuid references profiles(id) on delete set null,
  text text not null check (char_length(text) between 1 and 400),
  votes int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists forum_replies_post_idx on forum_replies (post, created_at);

create table if not exists forum_votes (
  user_id uuid not null references profiles(id) on delete cascade,
  target uuid not null,
  kind text not null check (kind in ('post','reply')),
  value smallint not null check (value in (-1, 1)),
  created_at timestamptz not null default now(),
  primary key (user_id, target)
);

-- Approved mechanic page of a user (the "usta" badge links to it).
create or replace function public.usta_page(u uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select id from mechanic_profiles where owner = u and status = 'approved' limit 1;
$$;
revoke execute on function public.usta_page(uuid) from public, anon;
grant execute on function public.usta_page(uuid) to authenticated, service_role;

alter table forum_posts enable row level security;
alter table forum_replies enable row level security;
alter table forum_votes enable row level security;

drop policy if exists "forum posts read" on forum_posts;
create policy "forum posts read" on forum_posts for select using (
  auth.role() = 'authenticated' and (not public.is_blocked_user(author) or author = auth.uid() or public.is_admin()));
drop policy if exists "forum posts insert" on forum_posts;
create policy "forum posts insert" on forum_posts for insert with check (
  author = auth.uid() and public.is_not_blocked());
drop policy if exists "forum posts update" on forum_posts;
create policy "forum posts update" on forum_posts for update
  using (author = auth.uid() or public.is_admin()) with check (author = auth.uid() or public.is_admin());
drop policy if exists "forum posts delete" on forum_posts;
create policy "forum posts delete" on forum_posts for delete using (author = auth.uid() or public.is_admin());

drop policy if exists "forum replies read" on forum_replies;
create policy "forum replies read" on forum_replies for select using (
  auth.role() = 'authenticated' and (not public.is_blocked_user(author) or author = auth.uid() or public.is_admin()));
drop policy if exists "forum replies insert" on forum_replies;
create policy "forum replies insert" on forum_replies for insert with check (
  author = auth.uid() and public.is_not_blocked() and exists (select 1 from forum_posts p where p.id = post));
drop policy if exists "forum replies delete" on forum_replies;
create policy "forum replies delete" on forum_replies for delete using (author = auth.uid() or public.is_admin());
-- forum_votes: no direct access (forum_vote() only).

create or replace function public.guard_forum_post() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or public.ym_trusted() then
    new.updated_at := now();
    return new;
  end if;
  if tg_op = 'INSERT' then
    if (select count(*) from forum_posts
        where author = new.author and created_at > now() - interval '1 hour') >= 5 then
      raise exception 'rate_limit: too many posts';
    end if;
    new.votes := 0; new.replies := 0; new.best_reply := null;
    new.created_at := now(); new.updated_at := now();
    return new;
  end if;
  if new.author is distinct from old.author or new.votes is distinct from old.votes
     or new.replies is distinct from old.replies or new.created_at is distinct from old.created_at then
    raise exception 'forbidden: server-managed forum fields';
  end if;
  if new.best_reply is not null and new.best_reply is distinct from old.best_reply
     and not exists (select 1 from forum_replies where id = new.best_reply and post = new.id) then
    raise exception 'forbidden: best answer must be a reply to this post';
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists trg_forum_post_guard on forum_posts;
create trigger trg_forum_post_guard before insert or update on forum_posts
  for each row execute function public.guard_forum_post();

create or replace function public.guard_forum_reply() returns trigger
language plpgsql security definer set search_path = public as $$
declare top uuid;
begin
  if not public.is_admin() and (select count(*) from forum_replies
      where author = new.author and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'rate_limit: too many replies';
  end if;
  if new.parent is not null then
    -- One level deep: an answer to an answer hangs under the top one.
    select coalesce(parent, id) into top from forum_replies where id = new.parent and post = new.post;
    if top is null then raise exception 'forbidden: parent is not in this post'; end if;
    new.parent := top;
  end if;
  new.votes := 0;
  new.created_at := now();
  return new;
end $$;
drop trigger if exists trg_forum_reply_guard on forum_replies;
create trigger trg_forum_reply_guard before insert on forum_replies
  for each row execute function public.guard_forum_reply();

-- Reply counter + best answer cleanup.
create or replace function public.on_forum_reply() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('ym.trusted', '1', true);
  if tg_op = 'INSERT' then
    update forum_posts set replies = replies + 1 where id = new.post;
  else
    update forum_posts set replies = greatest(replies - 1, 0),
           best_reply = case when best_reply = old.id then null else best_reply end
     where id = old.post;
    delete from forum_votes where target = old.id;
  end if;
  perform set_config('ym.trusted', '', true);
  return null;
end $$;
drop trigger if exists trg_forum_reply_count on forum_replies;
create trigger trg_forum_reply_count after insert or delete on forum_replies
  for each row execute function public.on_forum_reply();

create or replace function public.on_forum_post_deleted() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from forum_votes where target = old.id;
  return null;
end $$;
drop trigger if exists trg_forum_post_deleted on forum_posts;
create trigger trg_forum_post_deleted after delete on forum_posts
  for each row execute function public.on_forum_post_deleted();

-- ▲ (1) / ▼ (-1) / clear (0). Returns the new score.
create or replace function public.forum_vote(t uuid, k text, v int) returns int
language plpgsql security definer set search_path = public as $$
declare cur int; total int;
begin
  if auth.uid() is null or not public.is_not_blocked() then raise exception 'forbidden'; end if;
  if v not in (-1, 0, 1) or k not in ('post','reply') then raise exception 'bad vote'; end if;
  select value into cur from forum_votes where user_id = auth.uid() and target = t;
  cur := coalesce(cur, 0);
  if v = cur then
    if k = 'post' then select votes into total from forum_posts where id = t;
    else select votes into total from forum_replies where id = t; end if;
    return coalesce(total, 0);
  end if;
  if v = 0 then
    delete from forum_votes where user_id = auth.uid() and target = t;
  else
    insert into forum_votes (user_id, target, kind, value) values (auth.uid(), t, k, v)
    on conflict (user_id, target) do update set value = excluded.value, created_at = now();
  end if;
  perform set_config('ym.trusted', '1', true);
  if k = 'post' then
    update forum_posts set votes = votes + (v - cur) where id = t returning votes into total;
  else
    update forum_replies set votes = votes + (v - cur) where id = t returning votes into total;
  end if;
  perform set_config('ym.trusted', '', true);
  if total is null then raise exception 'not found'; end if;
  return total;
end $$;

-- Feed (or one post with p_id), with author names, usta badge, my vote.
create or replace function public.forum_feed(
  p_cat text default null, p_q text default null, p_sort text default 'new',
  p_mine boolean default false, p_id uuid default null, p_limit int default 100)
returns table (id uuid, author uuid, author_name text, author_usta uuid, cat text, title text, body text,
               bike text, photos text[], best_reply uuid, votes int, replies int, my_vote int,
               usta_replied boolean, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, p.author, pr.name, public.usta_page(p.author), p.cat, p.title, p.body,
         p.bike, p.photos, p.best_reply, p.votes, p.replies,
         coalesce((select v.value from forum_votes v where v.user_id = auth.uid() and v.target = p.id), 0)::int,
         exists (select 1 from forum_replies r where r.post = p.id and public.usta_page(r.author) is not null),
         p.created_at
  from forum_posts p
  left join profiles pr on pr.id = p.author
  where auth.role() = 'authenticated'
    and (not public.is_blocked_user(p.author) or p.author = auth.uid())
    and (p_id is null or p.id = p_id)
    and (p_cat is null or p.cat = p_cat)
    and (not p_mine or p.author = auth.uid())
    and (coalesce(p_q, '') = ''
         or p.title ilike '%' || replace(replace(p_q, '%', '\%'), '_', '\_') || '%'
         or p.body ilike '%' || replace(replace(p_q, '%', '\%'), '_', '\_') || '%')
  order by case when p_sort = 'top' then p.votes end desc nulls last, p.created_at desc
  limit least(greatest(coalesce(p_limit, 100), 1), 200);
$$;

create or replace function public.forum_thread(p uuid)
returns table (id uuid, parent uuid, author uuid, author_name text, author_usta uuid,
               text text, votes int, my_vote int, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.id, r.parent, r.author, pr.name, public.usta_page(r.author), r.text, r.votes,
         coalesce((select v.value from forum_votes v where v.user_id = auth.uid() and v.target = r.id), 0)::int,
         r.created_at
  from forum_replies r
  left join profiles pr on pr.id = r.author
  where auth.role() = 'authenticated' and r.post = p
    and (not public.is_blocked_user(r.author) or r.author = auth.uid())
  order by r.created_at
  limit 500;
$$;

revoke execute on function public.forum_vote(uuid, text, int) from public, anon;
grant execute on function public.forum_vote(uuid, text, int) to authenticated;
revoke execute on function public.forum_feed(text, text, text, boolean, uuid, int) from public, anon;
grant execute on function public.forum_feed(text, text, text, boolean, uuid, int) to authenticated;
revoke execute on function public.forum_thread(uuid) from public, anon;
grant execute on function public.forum_thread(uuid) to authenticated;
revoke execute on function public.guard_forum_post() from public, anon, authenticated;
revoke execute on function public.guard_forum_reply() from public, anon, authenticated;
revoke execute on function public.on_forum_reply() from public, anon, authenticated;
revoke execute on function public.on_forum_post_deleted() from public, anon, authenticated;

-- Push: a reply → the post author (and the author of the answer replied to).
drop trigger if exists trg_notify_forum on forum_replies;
create trigger trg_notify_forum after insert on forum_replies
  for each row execute function public.ym_notify();

-- Forum photos: public bucket, own folder only (same rules as the others).
insert into storage.buckets (id, name, public) values ('forum','forum', true)
on conflict (id) do nothing;
update storage.buckets set file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','image/heic']
  where id = 'forum';
drop policy if exists "storage public read media" on storage.objects;
create policy "storage public read media" on storage.objects
  for select using (bucket_id in ('avatars','sos-photos','listings','forum'));
drop policy if exists "storage auth insert own folder" on storage.objects;
create policy "storage auth insert own folder" on storage.objects for insert with check (
  bucket_id in ('avatars','sos-photos','listings','docs','forum')
  and auth.role() = 'authenticated' and public.is_not_blocked()
  and (storage.foldername(name))[1] = auth.uid()::text);

-- ═══════════════════════════════════════════════════════════════════════
-- v10 · user blocks (App Store guideline 1.2): anyone can block another
--       user. The app hides their posts, answers, comments, listings and
--       chats; the server stops messages between the two.
--       Idempotent, safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════
create table if not exists user_blocks (
  blocker uuid not null references profiles(id) on delete cascade,
  blocked uuid not null references profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked),
  check (blocker <> blocked)
);
alter table user_blocks enable row level security;
drop policy if exists "user blocks own read" on user_blocks;
create policy "user blocks own read" on user_blocks for select using (blocker = auth.uid());
drop policy if exists "user blocks own insert" on user_blocks;
create policy "user blocks own insert" on user_blocks for insert with check (blocker = auth.uid());
drop policy if exists "user blocks own delete" on user_blocks;
create policy "user blocks own delete" on user_blocks for delete using (blocker = auth.uid());

-- People I blocked, with names (Profile → Blocked users).
create or replace function public.my_blocks()
returns table (id uuid, name text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select b.blocked, p.name, b.created_at
  from user_blocks b left join profiles p on p.id = b.blocked
  where b.blocker = auth.uid()
  order by b.created_at desc;
$$;
revoke execute on function public.my_blocks() from public, anon;
grant execute on function public.my_blocks() to authenticated;

-- Chat messages: no message once either side blocked the other
-- (support chats stay open).
create or replace function public.guard_chat_message() returns trigger
language plpgsql security definer set search_path = public as $$
declare peer uuid;
begin
  select case when c.a = new.sender then c.b else c.a end into peer
    from chats c where c.id = new.chat and c.kind <> 'support';
  if peer is not null and exists (
       select 1 from user_blocks
        where (blocker = new.sender and blocked = peer)
           or (blocker = peer and blocked = new.sender)) then
    raise exception 'chat_closed: user blocked';
  end if;
  if (select count(*) from chat_messages
      where sender = new.sender and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'rate_limit: too many messages';
  end if;
  new.created_at := now();
  update chats set last_text = left(new.text, 120), last_at = now(), last_sender = new.sender
   where id = new.chat;
  return new;
end $$;
revoke execute on function public.guard_chat_message() from public, anon, authenticated;

-- ═══════════════════════════════════════════════════════════════════════
-- v9 · Fleets: courier agency dashboard (Readme §15, B2B). Idempotent.
--
-- An owner creates one fleet; couriers join it themselves with its code
-- (that is their consent to be seen). A courier's position is shared
-- only while their shift is on, and only with their fleet's owner.
-- Kilometres are summed per Baku day for reports and the leaderboard.
-- Tables have RLS on and no policies: everything goes through the
-- security-definer functions below.
-- ═══════════════════════════════════════════════════════════════════════
create table if not exists fleets (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null unique references profiles(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  code text not null unique,
  created_at timestamptz default now()
);
create table if not exists fleet_members (
  fleet uuid not null references fleets(id) on delete cascade,
  courier uuid not null unique references profiles(id) on delete cascade, -- one fleet per courier
  joined_at timestamptz default now(),
  primary key (fleet, courier)
);
create table if not exists fleet_live (
  courier uuid primary key references profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  speed_kmh real default 0,
  on_shift boolean default true,
  seen_at timestamptz default now()
);
create table if not exists fleet_days (
  courier uuid not null references profiles(id) on delete cascade,
  day date not null,
  km numeric(8,2) not null default 0,
  ride_sec int not null default 0,
  max_kmh real not null default 0,
  primary key (courier, day)
);
create index if not exists fleet_days_day_idx on fleet_days (day);
create table if not exists fleet_join_tries (
  who uuid not null references profiles(id) on delete cascade,
  tried_at timestamptz not null default now()
);
create index if not exists fleet_join_tries_idx on fleet_join_tries (who, tried_at);
alter table fleet_join_tries enable row level security;
revoke all on fleet_join_tries from anon, authenticated;
alter table fleets enable row level security;
alter table fleet_members enable row level security;
alter table fleet_live enable row level security;
alter table fleet_days enable row level security;
revoke all on fleets, fleet_members, fleet_live, fleet_days from anon, authenticated;

create or replace function public.fleet_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Baku')::date $$;

-- Fleet the caller owns or rides for (null if none).
create or replace function public.fleet_of_caller() returns uuid
language sql stable security definer set search_path = public as $$
  select coalesce((select id from fleets where owner = auth.uid()),
                  (select fleet from fleet_members where courier = auth.uid()));
$$;

create or replace function public.fleet_mine() returns json
language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); f fleets; n int; shift boolean;
begin
  select * into f from fleets where owner = me;
  if found then
    select count(*) into n from fleet_members where fleet = f.id;
    return json_build_object('role', 'owner', 'id', f.id, 'name', f.name, 'code', f.code, 'members', n);
  end if;
  select fl.* into f from fleets fl join fleet_members m on m.fleet = fl.id where m.courier = me;
  if found then
    select count(*) into n from fleet_members where fleet = f.id;
    select coalesce(on_shift and seen_at > now() - interval '15 minutes', false) into shift from fleet_live where courier = me;
    return json_build_object('role', 'courier', 'id', f.id, 'name', f.name, 'members', n,
      'owner_name', (select name from profiles where id = f.owner), 'on_shift', coalesce(shift, false));
  end if;
  return json_build_object('role', 'none');
end $$;

create or replace function public.fleet_new_code() returns text
language sql volatile as $$ select upper(substr(md5(gen_random_uuid()::text), 1, 8)) $$;

create or replace function public.fleet_create(p_name text) returns json
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); f fleets;
begin
  if me is null or not public.is_not_blocked() then raise exception 'not_allowed'; end if;
  if public.fleet_of_caller() is not null then raise exception 'fleet_exists'; end if;
  insert into fleets (owner, name, code) values (me, trim(p_name), public.fleet_new_code()) returning * into f;
  return json_build_object('id', f.id, 'code', f.code);
end $$;

create or replace function public.fleet_rename(p_name text) returns void
language sql security definer set search_path = public as $$
  update fleets set name = trim(p_name) where owner = auth.uid();
$$;

create or replace function public.fleet_regen_code() returns text
language sql security definer set search_path = public as $$
  update fleets set code = public.fleet_new_code() where owner = auth.uid() returning code;
$$;

-- Deletes the caller's fleet; its couriers stop being tracked.
create or replace function public.fleet_delete() returns void
language plpgsql security definer set search_path = public as $$
declare f uuid;
begin
  select id into f from fleets where owner = auth.uid();
  if f is null then return; end if;
  delete from fleet_live where courier in (select courier from fleet_members where fleet = f);
  delete from fleets where id = f;
end $$;

create or replace function public.fleet_join(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); f uuid;
begin
  if me is null or not public.is_not_blocked() then raise exception 'not_allowed'; end if;
  if public.fleet_of_caller() is not null then raise exception 'fleet_exists'; end if;
  -- Codes can't be guessed in bulk: at most 10 wrong tries an hour.
  -- Returns the fleet id, or null when no fleet has this code.
  if (select count(*) from fleet_join_tries where who = me and tried_at > now() - interval '1 hour') >= 10 then
    raise exception 'rate_limit: too many tries';
  end if;
  select id into f from fleets where code = upper(trim(p_code));
  if f is null then
    -- A raise would roll the logged try back; report "not found" as null.
    insert into fleet_join_tries (who) values (me);
    return null;
  end if;
  if (select count(*) from fleet_members where fleet = f) >= 500 then raise exception 'fleet_full'; end if;
  insert into fleet_members (fleet, courier) values (f, me);
  return f;
end $$;

create or replace function public.fleet_leave() returns void
language sql security definer set search_path = public as $$
  delete from fleet_members where courier = auth.uid();
  delete from fleet_live where courier = auth.uid();
$$;

-- Owner removes a courier.
create or replace function public.fleet_kick(c uuid) returns void
language sql security definer set search_path = public as $$
  delete from fleet_live where courier = c
    and exists (select 1 from fleet_members m join fleets f on f.id = m.fleet where m.courier = c and f.owner = auth.uid());
  delete from fleet_members m using fleets f
   where m.fleet = f.id and f.owner = auth.uid() and m.courier = c;
$$;

create or replace function public.fleet_shift(p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not p_on then update fleet_live set on_shift = false where courier = auth.uid(); end if;
end $$;

-- Courier's app, every ~30 s on shift: position + km since the last ping.
-- km is capped at 2 km per elapsed minute (120 km/h) so a bad fix or a
-- tampered client can't inflate the leaderboard.
create or replace function public.fleet_ping(p_lat double precision, p_lng double precision, p_kmh real, p_km real)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); prev timestamptz; gap double precision; k double precision; secs int := 0;
begin
  if me is null or not exists (select 1 from fleet_members where courier = me) then return; end if;
  if p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'bad_point'; end if;
  select seen_at into prev from fleet_live where courier = me and on_shift;
  gap := extract(epoch from now() - coalesce(prev, now()));
  k := greatest(0, least(coalesce(p_km, 0), case when prev is null then 0.5 else greatest(0.05, gap / 60.0 * 2) end));
  if prev is not null and gap < 300 then secs := gap::int; end if;
  insert into fleet_live (courier, lat, lng, speed_kmh, on_shift, seen_at)
    values (me, p_lat, p_lng, least(greatest(coalesce(p_kmh, 0), 0), 200), true, now())
    on conflict (courier) do update
      set lat = excluded.lat, lng = excluded.lng, speed_kmh = excluded.speed_kmh, on_shift = true, seen_at = now();
  insert into fleet_days (courier, day, km, ride_sec, max_kmh)
    values (me, public.fleet_today(), k, secs, least(greatest(coalesce(p_kmh, 0), 0), 200))
    on conflict (courier, day) do update
      set km = fleet_days.km + excluded.km,
          ride_sec = fleet_days.ride_sec + excluded.ride_sec,
          max_kmh = greatest(fleet_days.max_kmh, excluded.max_kmh);
end $$;

-- Owner's live board: every courier, position only while on shift,
-- today's km and their open SOS / crash, if any.
create or replace function public.fleet_live_list()
returns table (courier uuid, name text, phone text, lat double precision, lng double precision,
               speed_kmh real, on_shift boolean, seen_at timestamptz, km_today numeric,
               sos_id uuid, sos_lat double precision, sos_lng double precision, sos_at timestamptz, sos_auto boolean)
language sql stable security definer set search_path = public as $$
  select m.courier, p.name, p.phone,
         case when l.on_shift then l.lat end, case when l.on_shift then l.lng end,
         l.speed_kmh, coalesce(l.on_shift and l.seen_at > now() - interval '15 minutes', false), l.seen_at,
         coalesce(d.km, 0),
         s.id, st_y(s.geom::geometry), st_x(s.geom::geometry), s.created_at, coalesce(s.auto, false)
  from fleets f
  join fleet_members m on m.fleet = f.id
  join profiles p on p.id = m.courier
  left join fleet_live l on l.courier = m.courier
  left join fleet_days d on d.courier = m.courier and d.day = public.fleet_today()
  left join lateral (
    select e.id, e.geom, e.created_at, e.auto from sos_events e
     where e.sender = m.courier and e.status in ('active', 'responded', 'escalated')
       and e.created_at > now() - interval '24 hours'
     order by e.created_at desc limit 1) s on true
  where f.owner = auth.uid()
  order by s.created_at desc nulls last, p.name;
$$;

-- Leaderboard of the caller's fleet over the last `days` Baku days.
-- Couriers see names and km only, never positions or phones.
create or replace function public.fleet_board(days int)
returns table (courier uuid, name text, km numeric, rank int)
language sql stable security definer set search_path = public as $$
  with t as (
    select m.courier, p.name, coalesce(sum(d.km), 0) as km
    from fleet_members m
    join profiles p on p.id = m.courier
    left join fleet_days d on d.courier = m.courier
         and d.day > public.fleet_today() - least(greatest(days, 1), 93)
    where m.fleet = public.fleet_of_caller()
    group by m.courier, p.name)
  select courier, name, km, (rank() over (order by km desc))::int from t order by km desc, name;
$$;

-- Owner's report: one row per courier per day with any riding.
create or replace function public.fleet_report(p_from date, p_to date)
returns table (courier uuid, name text, day date, km numeric, ride_sec int, max_kmh real)
language sql stable security definer set search_path = public as $$
  select d.courier, p.name, d.day, d.km, d.ride_sec, d.max_kmh
  from fleets f
  join fleet_members m on m.fleet = f.id
  join fleet_days d on d.courier = m.courier and d.day between p_from and least(p_to, p_from + 92)
  join profiles p on p.id = d.courier
  where f.owner = auth.uid()
  order by d.day, p.name;
$$;

-- Courier's own days (their screen).
create or replace function public.fleet_my_days(days int)
returns table (day date, km numeric, ride_sec int, max_kmh real)
language sql stable security definer set search_path = public as $$
  select day, km, ride_sec, max_kmh from fleet_days
   where courier = auth.uid() and day > public.fleet_today() - least(greatest(days, 1), 93)
   order by day;
$$;

-- Push: the fleet owner of an SOS / crash sender (service_role only).
create or replace function public.fleet_sos_targets(s uuid)
returns table (user_id uuid, lang text, courier_name text)
language sql stable security definer set search_path = public as $$
  select o.id, o.lang, p.name
  from sos_events e
  join fleet_members m on m.courier = e.sender
  join fleets f on f.id = m.fleet
  join profiles o on o.id = f.owner and not o.blocked
  join profiles p on p.id = e.sender
  where e.id = s;
$$;

do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname like 'fleet\_%'
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    if f.proname in ('fleet_sos_targets', 'fleet_new_code') then
      execute format('revoke execute on function %s from authenticated', f.sig);
    else
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end $$;
