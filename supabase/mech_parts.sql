-- YoldashMoto · spare parts sold by mechanics (app + website).
-- Safe to run again. A part belongs to a mechanic page: it is public only
-- while that page is approved, and goes away with the page.
create table if not exists mech_parts (
  id uuid primary key default gen_random_uuid(),
  mechanic uuid not null references mechanic_profiles(id) on delete cascade,
  category text not null check (category in
    ('engine','carb','exhaust','electrics','battery','chain','brakes','tires','suspension','body','oils','other')),
  title text not null check (char_length(btrim(title)) between 2 and 80),
  price_azn int not null check (price_azn between 1 and 1000000),
  condition text not null default 'new' check (condition in ('new','used')),
  fits text check (char_length(fits) <= 80),               -- which bikes it fits
  description text check (char_length(description) <= 600),
  photos text[] not null default '{}' check (cardinality(photos) <= 5),
  in_stock boolean not null default true,
  blocked boolean not null default false,                  -- hidden by an admin
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists mech_parts_public_idx on mech_parts (created_at desc) where not blocked;
create index if not exists mech_parts_mechanic_idx on mech_parts (mechanic, created_at desc);

alter table mech_parts enable row level security;
revoke all on mech_parts from anon, authenticated;
grant select on mech_parts to anon, authenticated;
grant insert, update, delete on mech_parts to authenticated;

drop policy if exists "parts public" on mech_parts;
create policy "parts public" on mech_parts for select using (
  public.is_admin()
  or exists (select 1 from mechanic_profiles m where m.id = mechanic
             and (m.owner = (select auth.uid()) or (m.status = 'approved' and not mech_parts.blocked))));

drop policy if exists "parts insert own" on mech_parts;
create policy "parts insert own" on mech_parts for insert to authenticated with check (
  public.is_not_blocked()
  and exists (select 1 from mechanic_profiles m where m.id = mechanic
              and m.owner = (select auth.uid()) and m.status = 'approved'));

drop policy if exists "parts update own" on mech_parts;
create policy "parts update own" on mech_parts for update to authenticated
  using (public.is_admin()
    or exists (select 1 from mechanic_profiles m where m.id = mechanic and m.owner = (select auth.uid())))
  with check (public.is_admin()
    or (public.is_not_blocked()
        and exists (select 1 from mechanic_profiles m where m.id = mechanic and m.owner = (select auth.uid()))));

drop policy if exists "parts delete own" on mech_parts;
create policy "parts delete own" on mech_parts for delete to authenticated using (
  public.is_admin()
  or exists (select 1 from mechanic_profiles m where m.id = mechanic and m.owner = (select auth.uid())));

-- Only admins hide a part; at most 200 parts per mechanic.
create or replace function public.guard_mech_part() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  if public.is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.blocked := false;
    new.created_at := now();
    -- One at a time per mechanic, so parallel inserts cannot pass the limit.
    perform pg_advisory_xact_lock(hashtext('mech_parts:' || new.mechanic::text));
    if (select count(*) from mech_parts where mechanic = new.mechanic) >= 200 then
      raise exception 'parts_limit';
    end if;
  else
    if new.blocked is distinct from old.blocked then raise exception 'forbidden: admin-only'; end if;
    new.mechanic := old.mechanic;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;
revoke all on function public.guard_mech_part() from public, anon, authenticated;
drop trigger if exists trg_mech_part_guard on mech_parts;
create trigger trg_mech_part_guard before insert or update on mech_parts
  for each row execute function public.guard_mech_part();

notify pgrst, 'reload schema';
select 'mech_parts ready' as status, count(*) as parts from mech_parts;
