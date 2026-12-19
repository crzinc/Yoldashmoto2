-- YoldashMoto · card payments on the website (Epoint.az).
-- The website sells the same one-time products as Google Play (VIP, boost,
-- TOP) and applies them with the same billing_grant(), so a purchase shows in
-- the app at once. Prices live in web_prices (edit them in the Table Editor).
--
-- Flow: the signed-in user starts a payment (web_pay_start, price from the
-- database) → the site sends the browser to Epoint → on return the site asks
-- Epoint for the status and settles it (web_pay_settle); open payments are
-- re-checked every 5 minutes by the ym-webpay cron job (the Epoint keys are
-- shared with Sayyah, whose result_url receives the callbacks, so we do not
-- rely on them). Order ids start with "ym" so they never clash with Sayyah's.
--
-- The site's server calls the secret-guarded functions with the anon key and
-- private.config 'notify_secret' (= NOTIFY_SECRET on Vercel).
-- Safe to run again.

create table if not exists web_prices (
  product text primary key,
  effect text not null check (effect in ('vip', 'boost', 'top')),
  days int not null check (days between 1 and 365),
  amount numeric(8,2) not null check (amount > 0),
  active boolean not null default true
);
alter table web_prices enable row level security;
drop policy if exists "prices are public" on web_prices;
create policy "prices are public" on web_prices for select using (true);
grant select on web_prices to anon, authenticated;

-- Starting prices (AZN). Change them here or in the Table Editor.
insert into web_prices (product, effect, days, amount) values
  ('ym_listing_boost',   'boost', 30, 1.00),
  ('ym_listing_vip_7d',  'vip',    7, 3.00),
  ('ym_listing_vip_30d', 'vip',   30, 8.00),
  ('ym_page_top_7d',     'top',    7, 5.00)
on conflict (product) do nothing;

create table if not exists web_payments (
  order_id text primary key default 'ym' || replace(gen_random_uuid()::text, '-', ''),
  user_id uuid not null references profiles(id) on delete cascade,
  product text not null references web_prices(product),
  target_id uuid not null,
  amount numeric(8,2) not null check (amount > 0),
  -- refund_due: paid, but the listing / page was gone; refund it in Epoint.
  status text not null default 'new' check (status in ('new', 'paid', 'failed', 'refund_due')),
  transaction text,
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
create index if not exists web_payments_user_idx on web_payments (user_id, created_at desc);
create index if not exists web_payments_open_idx on web_payments (created_at) where status = 'new';
alter table web_payments enable row level security;
revoke all on web_payments from anon, authenticated;
grant select on web_payments to authenticated;
drop policy if exists "own web payments" on web_payments;
create policy "own web payments" on web_payments
  for select to authenticated using (user_id = (select auth.uid()) or (select public.is_admin()));

create or replace function public.web_secret_ok(secret text) returns boolean
language sql stable security definer set search_path = public as $$
  select secret is not null and secret = (select value from private.config where key = 'notify_secret');
$$;
revoke execute on function public.web_secret_ok(text) from public, anon, authenticated;

-- Signed-in user: start a payment for their own listing (vip / boost) or
-- mechanic / tow page (top). At most 10 open payments per hour.
create or replace function public.web_pay_start(p_product text, p_target uuid)
returns table (order_id text, amount numeric, title text)
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); pr web_prices; t text;
begin
  if me is null then raise exception 'auth_required'; end if;
  select * into pr from web_prices where product = p_product and active;
  if pr.product is null then raise exception 'unknown_product' using errcode = 'P0010'; end if;
  if pr.effect in ('vip', 'boost') then
    select l.title into t from listings l where l.id = p_target and l.seller = me and not l.blocked;
  else
    select coalesce(nullif(trim(m.display_name), ''), 'Usta') into t
      from mechanic_profiles m where m.id = p_target and m.owner = me;
    if t is null then
      select w.name into t from tow_profiles w where w.id = p_target and w.owner = me;
    end if;
  end if;
  if t is null then raise exception 'not_yours' using errcode = 'P0011'; end if;
  if (select count(*) from web_payments w where w.user_id = me and w.created_at > now() - interval '1 hour') >= 10 then
    raise exception 'rate_limited';
  end if;
  return query
    insert into web_payments as w (user_id, product, target_id, amount)
    values (me, pr.product, p_target, pr.amount)
    returning w.order_id, w.amount, t;
end $$;
revoke execute on function public.web_pay_start(text, uuid) from public, anon;
grant execute on function public.web_pay_start(text, uuid) to authenticated;

-- Server only (secret): read a payment, remember Epoint's transaction, settle.
create or replace function public.web_pay_get(secret text, oid text)
returns table (order_id text, status text, transaction text, amount numeric)
language sql stable security definer set search_path = public as $$
  select w.order_id, w.status, w.transaction, w.amount from web_payments w
   where w.order_id = oid and public.web_secret_ok(secret);
$$;

create or replace function public.web_pay_set_tx(secret text, oid text, tx text) returns void
language sql security definer set search_path = public as $$
  update web_payments set transaction = tx
   where order_id = oid and status = 'new' and transaction is null and public.web_secret_ok(secret);
$$;

-- Open payments with a transaction, for the 5-minute re-check (2 days back).
create or replace function public.web_pay_open(secret text)
returns table (order_id text, transaction text)
language sql stable security definer set search_path = public as $$
  select w.order_id, w.transaction from web_payments w
   where public.web_secret_ok(secret) and w.status = 'new' and w.transaction is not null
     and w.created_at > now() - interval '2 days'
   order by w.created_at limit 50;
$$;

-- Records Epoint's verdict once and applies the purchase with billing_grant
-- (the same path as Google Play). Returns the payment's status afterwards.
create or replace function public.web_pay_settle(secret text, oid text, ok boolean, paid numeric, tx text)
returns text
language plpgsql security definer set search_path = public as $$
declare w web_payments; pr web_prices; r text;
begin
  if not public.web_secret_ok(secret) then raise exception 'forbidden' using errcode = '42501'; end if;
  select * into w from web_payments where order_id = oid for update;
  if w.order_id is null then return null; end if;
  if w.status <> 'new' then return w.status; end if;
  if not ok or paid is null or paid < w.amount then
    update web_payments set status = 'failed', transaction = coalesce(tx, transaction) where order_id = oid;
    return 'failed';
  end if;
  select * into pr from web_prices where product = w.product;
  r := public.billing_grant('epoint:' || w.order_id, coalesce(tx, w.transaction), w.user_id, w.product,
                            pr.effect, w.target_id, pr.days, false);
  update web_payments
     set status = case when r = 'granted' then 'paid' else 'refund_due' end,
         paid_at = now(), transaction = coalesce(tx, transaction)
   where order_id = oid;
  return case when r = 'granted' then 'paid' else 'refund_due' end;
end $$;

revoke execute on function public.web_pay_get(text, text) from public;
revoke execute on function public.web_pay_set_tx(text, text, text) from public;
revoke execute on function public.web_pay_open(text) from public;
revoke execute on function public.web_pay_settle(text, text, boolean, numeric, text) from public;
grant execute on function public.web_pay_get(text, text) to anon, authenticated;
grant execute on function public.web_pay_set_tx(text, text, text) to anon, authenticated;
grant execute on function public.web_pay_open(text) to anon, authenticated;
grant execute on function public.web_pay_settle(text, text, boolean, numeric, text) to anon, authenticated;

-- Every 5 minutes: ask the site to re-check open payments with Epoint.
create extension if not exists pg_net;
create extension if not exists pg_cron;
create or replace function public.web_pay_tick() returns void
language plpgsql security definer set search_path = public as $$
declare s text := (select value from private.config where key = 'notify_secret');
begin
  if s is null or not exists (select 1 from web_payments where status = 'new' and transaction is not null
                                and created_at > now() - interval '2 days') then
    return;
  end if;
  perform net.http_post(
    url := 'https://yoldashmoto-teal.vercel.app/api/odenis/yoxla',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-ym-secret', s));
end $$;
revoke execute on function public.web_pay_tick() from public, anon, authenticated;
select cron.unschedule(jobid) from cron.job where jobname = 'ym-webpay';
select cron.schedule('ym-webpay', '*/5 * * * *', 'select public.web_pay_tick()');

-- Check: prices and the job.
select product, effect, days, amount, active, (select count(*) from cron.job where jobname = 'ym-webpay') as job
  from web_prices order by amount;
