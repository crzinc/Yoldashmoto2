-- YoldashMoto · sign in with Google / Apple. Safe to run again.
-- Run this BEFORE turning the providers on in Supabase Auth.

-- "Confirm email" is off (usernames use synthetic addresses), so without this
-- guard anyone could register somebody else's Gmail address with a password
-- and later share the account that person opens with Google.
create or replace function public.guard_auth_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  prov text := new.raw_app_meta_data->>'provider';
  ours boolean := coalesce(new.email, '') ~* '@(users|phone)\.yoldashmoto\.app$';
begin
  if tg_op = 'INSERT' then
    if coalesce(prov, 'email') = 'email' and coalesce(new.email, '') <> '' and not ours then
      raise exception 'forbidden: use Google or Apple for this e-mail';
    end if;
    if prov in ('google', 'apple') and ours then raise exception 'forbidden: reserved e-mail'; end if;
  elsif coalesce(old.email, '') <> '' and coalesce(new.email, '') <> ''
        and lower(new.email) <> lower(old.email) then
    -- The app and the site never change an account's e-mail.
    raise exception 'forbidden: e-mail cannot be changed';
  end if;
  return new;
end $$;
revoke all on function public.guard_auth_email() from public, anon, authenticated;
drop trigger if exists trg_guard_auth_email on auth.users;
create trigger trg_guard_auth_email before insert or update of email on auth.users
  for each row execute function public.guard_auth_email();

-- Same for linking: Supabase joins a Google / Apple identity to the account with
-- the same e-mail, so nobody may arrive with an address of our own domain.
create or replace function public.guard_auth_identity() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.provider in ('google', 'apple')
     and coalesce(new.identity_data->>'email', '') ~* '@(users|phone)\.yoldashmoto\.app$' then
    raise exception 'forbidden: reserved e-mail';
  end if;
  return new;
end $$;
revoke all on function public.guard_auth_identity() from public, anon, authenticated;
drop trigger if exists trg_guard_auth_identity on auth.identities;
create trigger trg_guard_auth_identity before insert or update on auth.identities
  for each row execute function public.guard_auth_identity();

-- @username for people who did not pick one: "elvin4821".
create or replace function public.free_username(full_name text) returns text
language plpgsql security definer set search_path = public as $$
declare
  base text := split_part(btrim(coalesce(full_name, '')), ' ', 1);
  u text;
begin
  base := lower(translate(base, 'ƏəIıİiÖöÜüÇçŞşĞğ', 'EeIiIiOoUuCcSsGg'));
  base := left(regexp_replace(base, '[^a-z0-9]', '', 'g'), 14);
  if base !~ '[a-z]' or char_length(base) < 2 then base := 'rider'; end if;
  for i in 1..20 loop
    u := base || (1000 + floor(random() * 9000))::int::text;
    if not exists (select 1 from profiles where lower(username) = u) then return u; end if;
  end loop;
  return 'rider' || left(replace(gen_random_uuid()::text, '-', ''), 12);
end $$;
revoke all on function public.free_username(text) from public, anon, authenticated;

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
    un := public.free_username(nm);
    ph := null;
  end if;
  if un is null and ph is null then return new; end if;
  if ph is not null and left(ph, 1) <> '+' then ph := '+' || ph; end if;
  insert into public.profiles (id, username, name, phone, role, riding_type, lang)
  values (
    new.id, un,
    coalesce(nm, un, ph),
    ph,
    case when m->>'role' in ('rider','mechanic','tow') then m->>'role' else 'rider' end,
    case when m->>'riding' in ('personal','courier','both') then m->>'riding' else 'personal' end,
    case when m->>'lang' in ('az','ru','en') then m->>'lang' else 'az' end)
  on conflict do nothing;
  return new;
end $$;
revoke all on function public.handle_new_user() from public, anon, authenticated;

-- foreign_emails should be 0: password accounts opened with a real address.
select 'social_login ready' as status,
       (select count(*) from auth.users
         where email !~* '@(users|phone)\.yoldashmoto\.app$'
           and coalesce(raw_app_meta_data->>'provider', 'email') = 'email') as foreign_emails;
