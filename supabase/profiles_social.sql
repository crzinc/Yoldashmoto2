-- YoldashMoto · people's profiles: photo, bio, motorcycle photos, first-login
-- questions for Google / Apple accounts. Safe to run again.

-- ───────────── Columns ─────────────
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles' and column_name = 'needs_setup') then
    alter table profiles add column needs_setup boolean not null default false;
    -- Google / Apple accounts opened before this got a made-up @username:
    -- ask them too, once.
    perform set_config('ym.trusted', '1', true);
    update profiles p set needs_setup = true
      from auth.users u
     where u.id = p.id
       and coalesce(u.raw_app_meta_data->>'provider', '') in ('google', 'apple')
       and coalesce(u.email, '') !~* '@(users|phone)\.yoldashmoto\.app$';
    perform set_config('ym.trusted', '', true);
  end if;
end $$;
alter table profiles add column if not exists bio text;
alter table profiles add column if not exists photos text[] not null default '{}';
alter table bikes add column if not exists photo_url text;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'profiles_bio_chk') then
    alter table profiles add constraint profiles_bio_chk check (char_length(bio) <= 160);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'profiles_photos_chk') then
    alter table profiles add constraint profiles_photos_chk check (cardinality(photos) <= 12);
  end if;
end $$;

-- ───────────── Photos come only from the owner's own upload folder ─────────────
-- (a foreign address would show strangers the visitor's IP, or a changing picture)
create or replace function public.own_photo(u text, uid uuid) returns boolean
language sql immutable as $$
  select u ~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/(avatars|listings)/' || uid::text || '/[A-Za-z0-9._-]+$');
$$;

create or replace function public.guard_profile_media() returns trigger
language plpgsql security definer set search_path = public as $$
declare u text;
begin
  if public.ym_trusted() then return new; end if;
  if tg_op = 'UPDATE' and not public.is_admin() then new.needs_setup := old.needs_setup; end if;
  if new.photo_url is not null and (tg_op = 'INSERT' or new.photo_url is distinct from old.photo_url)
     and not public.own_photo(new.photo_url, new.id) then
    raise exception 'bad_photo';
  end if;
  if tg_op = 'INSERT' or new.photos is distinct from old.photos then
    foreach u in array coalesce(new.photos, '{}') loop
      if u is null or not public.own_photo(u, new.id) then raise exception 'bad_photo'; end if;
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists trg_profile_media on profiles;
create trigger trg_profile_media before insert or update on profiles
  for each row execute function public.guard_profile_media();

create or replace function public.guard_bike_photo() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.photo_url is not null and (tg_op = 'INSERT' or new.photo_url is distinct from old.photo_url)
     and not public.own_photo(new.photo_url, new.owner) then
    raise exception 'bad_photo';
  end if;
  return new;
end $$;
drop trigger if exists trg_bike_photo on bikes;
create trigger trg_bike_photo before insert or update on bikes
  for each row execute function public.guard_bike_photo();
revoke all on function public.guard_profile_media() from public, anon, authenticated;
revoke all on function public.guard_bike_photo() from public, anon, authenticated;

-- ───────────── First login with Google / Apple ─────────────
-- As in social_login.sql, plus needs_setup.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  social boolean := coalesce(new.raw_app_meta_data->>'provider', '') in ('google', 'apple');
  un text := nullif(lower(trim(m->>'username')), '');
  ph text := coalesce(nullif(m->>'phone', ''), nullif(new.phone, ''));
  nm text := nullif(left(trim(coalesce(nullif(trim(m->>'name'), ''), m->>'full_name', '')), 40), '');
begin
  if social then
    un := public.free_username(nm); -- until the person picks their own
    ph := null;
  end if;
  if un is null and ph is null then return new; end if;
  if ph is not null and left(ph, 1) <> '+' then ph := '+' || ph; end if;
  insert into public.profiles (id, username, name, phone, role, riding_type, lang, needs_setup)
  values (
    new.id, un,
    coalesce(nm, un, ph),
    ph,
    case when m->>'role' in ('rider','mechanic','tow') then m->>'role' else 'rider' end,
    case when m->>'riding' in ('personal','courier','both') then m->>'riding' else 'personal' end,
    case when m->>'lang' in ('az','ru','en') then m->>'lang' else 'az' end,
    social)
  on conflict do nothing;
  return new;
end $$;
revoke all on function public.handle_new_user() from public, anon, authenticated;

-- The answers: @username (once, and only for accounts that do not sign in
-- with it), name, phone, how they ride.
create or replace function public.finish_setup(p_username text, p_name text, p_phone text, p_riding text) returns void
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  un text := lower(trim(leading '@' from trim(coalesce(p_username, ''))));
  mail text;
begin
  if me is null then raise exception 'auth_required'; end if;
  select lower(email) into mail from auth.users where id = me;
  if coalesce(mail, '') = '' or mail ~ '@(users|phone)\.yoldashmoto\.app$'
     or not exists (select 1 from profiles where id = me and needs_setup) then
    raise exception 'forbidden: setup is done';
  end if;
  if un !~ '^[a-z0-9_.]{3,24}$' then raise exception 'bad_username'; end if;
  if char_length(trim(coalesce(p_name, ''))) not between 2 and 40 then raise exception 'bad_name'; end if;
  -- Also not the sign-in name of somebody's password account.
  if exists (select 1 from profiles where lower(username) = un and id <> me)
     or exists (select 1 from auth.users where lower(email) = un || '@users.yoldashmoto.app') then
    raise exception 'username_taken';
  end if;
  perform set_config('ym.trusted', '1', true);
  begin
    update profiles set username = un, name = trim(p_name), phone = nullif(trim(p_phone), ''),
           riding_type = case when p_riding in ('personal','courier','both') then p_riding else riding_type end,
           needs_setup = false
     where id = me;
  exception when unique_violation then
    perform set_config('ym.trusted', '', true);
    raise exception 'username_taken';
  end;
  perform set_config('ym.trusted', '', true);
end $$;

-- ───────────── A person's page ─────────────
-- For signed-in people. No phone, plate, e-mail or place; nothing when either
-- side blocked the other.
create or replace function public.public_profile(p_id uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', p.id, 'name', p.name, 'username', p.username, 'photo_url', p.photo_url,
    'bio', p.bio, 'photos', p.photos, 'role', p.role, 'created_at', p.created_at,
    'friends', (select count(*) from friendships f where f.status = 'accepted' and p.id in (f.requester, f.addressee)),
    'friend_state', (select case when f.status = 'accepted' then 'friend'
                                 when f.requester = auth.uid() then 'outgoing' else 'incoming' end
                       from friendships f
                      where (f.requester = auth.uid() and f.addressee = p.id) or (f.requester = p.id and f.addressee = auth.uid())
                      order by f.status limit 1),
    'mechanic', (select m.id from mechanic_profiles m where m.owner = p.id and m.status = 'approved' limit 1),
    'tow', (select t.id from tow_profiles t where t.owner = p.id and t.verified and not coalesce(t.suspended, false) limit 1),
    'bikes', coalesce((select json_agg(json_build_object('id', b.id, 'make', b.make, 'model', b.model, 'year', b.year,
                                                         'cc', b.cc, 'photo_url', b.photo_url) order by b.created_at)
                         from bikes b where b.owner = p.id), '[]'::json))
    from profiles p
   where p.id = p_id and auth.uid() is not null
     and (p.id = auth.uid() or not coalesce(p.blocked, false))
     and not exists (select 1 from user_blocks k
                      where (k.blocker = auth.uid() and k.blocked = p.id) or (k.blocker = p.id and k.blocked = auth.uid()));
$$;

-- ───────────── Friends and rides, now with the photo ─────────────
drop function if exists public.friends_list();
create function public.friends_list()
returns table (id uuid, name text, username text, state text, photo_url text)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.username,
         case when f.status = 'accepted' then 'friend' when f.requester = auth.uid() then 'outgoing' else 'incoming' end,
         p.photo_url
    from friendships f
    join profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end
   where auth.uid() in (f.requester, f.addressee)
   order by f.status desc, p.name;
$$;

drop function if exists public.friends_live();
create function public.friends_live()
returns table (id uuid, name text, username text, lat double precision, lng double precision,
               speed_kmh real, updated_at timestamptz, photo_url text)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.username, l.lat, l.lng, l.speed_kmh, l.updated_at, p.photo_url
    from friendships f
    join profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end
    join live_locations l on l.user_id = p.id
   where f.status = 'accepted' and auth.uid() in (f.requester, f.addressee)
     and p.share_with_friends and l.updated_at > now() - interval '12 hours';
$$;

drop function if exists public.ride_live();
create function public.ride_live()
returns table (id uuid, name text, username text, lat double precision, lng double precision,
               speed_kmh real, updated_at timestamptz, photo_url text)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.username, l.lat, l.lng, l.speed_kmh, l.updated_at, p.photo_url
    from ride_members m
    join profiles p on p.id = m.user_id
    left join live_locations l on l.user_id = m.user_id and l.updated_at > now() - interval '12 hours'
   where m.ride = public.my_ride_id();
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.finish_setup(text, text, text, text)', 'public.public_profile(uuid)',
    'public.friends_list()', 'public.friends_live()', 'public.ride_live()'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

notify pgrst, 'reload schema';
select 'profiles_social ready' as status, count(*) filter (where needs_setup) as will_be_asked from profiles;
