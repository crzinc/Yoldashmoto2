-- Directory details: what a mechanic fixes and for which makes, how a tow
-- truck prices and how fast it arrives. Idempotent, safe to re-run.

-- ---------- mechanics ----------
alter table mechanic_profiles add column if not exists skills text[] not null default '{}';
alter table mechanic_profiles add column if not exists brands text[] not null default '{}';
alter table mechanic_profiles add column if not exists price_from int;
alter table mechanic_profiles add column if not exists years_exp int;

alter table mechanic_profiles drop constraint if exists mech_skills_chk;
alter table mechanic_profiles add constraint mech_skills_chk check (
  cardinality(skills) <= 12 and skills <@ array[
    'engine','fuel','electrics','chain','brakes','tires',
    'suspension','battery','diagnostics','service','tuning','body']::text[]);
alter table mechanic_profiles drop constraint if exists mech_brands_chk;
alter table mechanic_profiles add constraint mech_brands_chk check (
  cardinality(brands) <= 20 and coalesce(length(array_to_string(brands, ',')), 0) <= 600);
alter table mechanic_profiles drop constraint if exists mech_price_from_chk;
alter table mechanic_profiles add constraint mech_price_from_chk check (price_from is null or price_from between 0 and 100000);
alter table mechanic_profiles drop constraint if exists mech_years_chk;
alter table mechanic_profiles add constraint mech_years_chk check (years_exp is null or years_exp between 0 and 70);

create index if not exists mech_skills_idx on mechanic_profiles using gin (skills);

-- ---------- tow trucks ----------
alter table tow_profiles add column if not exists eta_min int;
alter table tow_profiles add column if not exists price_from int;
alter table tow_profiles add column if not exists price_km numeric(6,2);
alter table tow_profiles add column if not exists max_bikes int;

alter table tow_profiles drop constraint if exists tow_eta_chk;
alter table tow_profiles add constraint tow_eta_chk check (eta_min is null or eta_min between 1 and 600);
alter table tow_profiles drop constraint if exists tow_price_from_chk;
alter table tow_profiles add constraint tow_price_from_chk check (price_from is null or price_from between 0 and 100000);
alter table tow_profiles drop constraint if exists tow_price_km_chk;
alter table tow_profiles add constraint tow_price_km_chk check (price_km is null or price_km between 0 and 1000);
alter table tow_profiles drop constraint if exists tow_max_bikes_chk;
alter table tow_profiles add constraint tow_max_bikes_chk check (max_bikes is null or max_bikes between 1 and 20);

notify pgrst, 'reload schema';
