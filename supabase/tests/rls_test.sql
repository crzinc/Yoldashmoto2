-- RLS / guard regression tests. Run via supabase/tests/run.sh.
\set ON_ERROR_STOP 1
set client_min_messages = warning;

create function pg_temp.ok(cond boolean, msg text) returns void language plpgsql as $$
begin if cond is not true then raise exception 'FAIL: %', msg; end if; end $$;
-- Run [sql] as user [u]; returns the error text or null.
create function pg_temp.try_as(u uuid, sql text) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), true);
  perform set_config('request.jwt.claim.role', case when u is null then 'anon' else 'authenticated' end, true);
  execute format('set local role %s', case when u is null then 'anon' else 'authenticated' end);
  begin
    execute sql;
  exception when others then
    reset role;
    return sqlerrm;
  end;
  reset role;
  return null;
end $$;
create function pg_temp.val_as(u uuid, sql text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  set local role authenticated;
  execute sql into r;
  reset role;
  return r;
end $$;

begin;
-- Paid mode for the billing tests (free mode is tested on its own below).
update app_settings set value = '{"on": false}' where key = 'free_mode';
insert into private.config values ('notify_url', 'http://x/notify'), ('notify_secret', 's');
insert into auth.users(id, phone, raw_user_meta_data) values
 ('a0000000-0000-0000-0000-00000000000a', '994501111111', '{"name":"Alice","role":"rider","riding":"courier","username":"Alice_1"}'),
 ('b0000000-0000-0000-0000-00000000000b', null, '{"name":"Bob","role":"mechanic","username":"bob"}'),
 ('c0000000-0000-0000-0000-00000000000c', '994503333333', '{"name":"Carl","role":"admin","username":"carl"}'),
 ('d0000000-0000-0000-0000-00000000000d', null, '{}');

-- sign-up trigger
select pg_temp.ok((select count(*) from profiles) = 3, 'profiles created by trigger');
select pg_temp.ok((select phone from profiles where name = 'Alice') = '+994501111111', 'phone normalized');
select pg_temp.ok((select count(*) from profiles where username is not null) = 3, 'usernames stored');
select pg_temp.ok((select riding_type from profiles where name = 'Alice') = 'courier', 'riding from metadata');
select pg_temp.ok((select role from profiles where name = 'Carl') = 'rider', 'role admin rejected');

-- privilege escalation
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into profiles(id,name,username,is_admin) values ('d0000000-0000-0000-0000-00000000000d','D','dave',true)$$) is null, 'own insert allowed');
select pg_temp.ok((select is_admin from profiles where name = 'D') = false, 'insert cannot grant admin');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update profiles set is_admin = true where id = auth.uid()$$) like '%forbidden%', 'update cannot grant admin');
select pg_temp.ok((select username from profiles where name = 'Alice') = 'alice_1', 'username lowercased');
select pg_temp.ok((select phone is null from profiles where name = 'Bob'), 'phone optional');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update profiles set username = 'carl2' where id = auth.uid()$$) like '%forbidden%', 'username immutable');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update profiles set phone = '+994509999999' where id = auth.uid()$$) is null, 'phone editable');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update profiles set phone = '12345' where id = auth.uid()$$) like '%profiles_phone_chk%', 'phone format checked');
select pg_temp.ok(pg_temp.try_as(null, $$select username_available('bob')$$) is null, 'anon can check username');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select username_available('BOB')$$) = 'false', 'username taken (case-insensitive)');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update profiles set name = 'Alice B', emergency_contacts = '{+994551112233}' where id = auth.uid()$$) is null, 'own name editable');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select count(*) from profiles$$) = '1', 'profiles: only own row visible');

-- SOS lifecycle
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into sos_events(id,sender,problem_id,geom,status,created_at) values ('5a000000-0000-0000-0000-000000000001', auth.uid(),'tire','SRID=4326;POINT(49.86 40.40)','resolved', now() - interval '1 day')$$) is null, 'sos insert');
select pg_temp.ok((select status from sos_events where id = '5a000000-0000-0000-0000-000000000001') = 'active', 'sos status forced active');
select pg_temp.ok((select created_at > now() - interval '1 minute' from sos_events where id = '5a000000-0000-0000-0000-000000000001'), 'sos created_at forced');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into sos_events(id,sender,problem_id,geom) values ('5a000000-0000-0000-0000-000000000001', auth.uid(),'tire','SRID=4326;POINT(49.86 40.40)')$$) like '%duplicate key%', 'offline retry is idempotent (pk)');
select pg_temp.ok((select status from sos_events where id = '5a000000-0000-0000-0000-000000000001') = 'active', 'failed retry did not expire the sos');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from sos_events$$) = '1', 'others see open sos');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update sos_events set status = 'resolved'$$) like '%close_sos%', 'direct status change blocked');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into sos_responders(sos, rider) values ('5a000000-0000-0000-0000-000000000001', auth.uid())$$) is not null, 'direct responder insert blocked');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select respond_to_sos('5a000000-0000-0000-0000-000000000001')$$) = 'true', 'respond ok');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select respond_to_sos('5a000000-0000-0000-0000-000000000001')$$) = 'false', 'cannot respond to own sos');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c',
  $$select count(*) from sos_responders$$) = '0', 'outsider cannot see responders');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select count(*) from sos_responders$$) = '1', 'sender sees responders');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select count(*) from sos_responders_list('5a000000-0000-0000-0000-000000000001')$$) = '1', 'responders list rpc');
-- a new SOS supersedes the open one
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into sos_events(id,sender,problem_id,geom,auto) values ('5a000000-0000-0000-0000-000000000002', auth.uid(),'accident','SRID=4326;POINT(49.86 40.40)',true)$$) is null, 'second sos');
select pg_temp.ok((select status from sos_events where id = '5a000000-0000-0000-0000-000000000001') = 'expired', 'old sos superseded');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c',
  $$select count(*) from sos_events$$) = '1', 'closed sos hidden from outsiders');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from sos_events$$) = '2', 'responder still sees the closed sos');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select close_sos('5a000000-0000-0000-0000-000000000002', true)$$) = 'true', 'close_sos');
-- rate limit (2 used, 3 more allowed, 6th rejected)
select pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into sos_events(sender,problem_id,geom) select auth.uid(),'fuel','SRID=4326;POINT(49.86 40.40)' from generate_series(1,3)$$);
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into sos_events(sender,problem_id,geom) values (auth.uid(),'fuel','SRID=4326;POINT(49.86 40.40)')$$) like 'rate_limit%', 'sos rate limit');
select pg_temp.ok(pg_temp.try_as(null, $$select * from nearby_sos(40.4, 49.86, 5)$$) like '%permission denied%', 'anon cannot call rpc');

-- push webhook payload
select pg_temp.ok((select count(*) from net.calls where body->>'table' = 'sos_responders') = 1, 'responder webhook');
select pg_temp.ok((select (body->>'lat')::float between 40.39 and 40.41 from net.calls where body->>'table' = 'sos_events' and body->>'op' = 'INSERT' limit 1), 'webhook has coordinates');
select pg_temp.ok((select (body->'record'->>'auto')::bool from net.calls where body->'record'->>'id' = '5a000000-0000-0000-0000-000000000002' and body->>'op' = 'INSERT'), 'auto flag in payload');

-- orders
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into mechanic_orders(id,rider,problem_id,geom,status,price_final) values ('0a000000-0000-0000-0000-000000000001',auth.uid(),'tire','SRID=4326;POINT(49.86 40.40)','closed',1)$$) is null, 'order insert');
select pg_temp.ok((select status = 'searching' and price_final is null from mechanic_orders where id = '0a000000-0000-0000-0000-000000000001'), 'order fields forced');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into mechanic_orders(rider,problem_id,geom) values (auth.uid(),'tire','SRID=4326;POINT(49.86 40.40)')$$) like 'rate_limit%', 'one live order');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update mechanic_orders set status = 'closed'$$) like '%forbidden%', 'rider cannot close a searching order');
-- "search again" restarts the order clock
select set_config('ym.trusted', '1', true);
update mechanic_orders set status = 'noMechanic', created_at = now() - interval '3 hours'
 where id = '0a000000-0000-0000-0000-000000000001';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update mechanic_orders set status = 'searching' where id = '0a000000-0000-0000-0000-000000000001'$$) is null, 'rider searches again');
select pg_temp.ok((select created_at > now() - interval '1 minute' from mechanic_orders where id = '0a000000-0000-0000-0000-000000000001'), 'search again resets created_at');

-- mechanic approval + reviews
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into mechanic_profiles(id,owner,kind,status,rating) values ('3e000000-0000-0000-0000-000000000001',auth.uid(),'mobile','approved',5)$$) is null, 'mechanic insert');
select pg_temp.ok((select status from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b') = 'unpaid', 'cannot self-approve (page waits for a card)');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into reviews(author,target_mechanic,stars) values (auth.uid(),'3e000000-0000-0000-0000-000000000001',1)$$) is not null, 'review without closed order blocked');
select set_config('ym.trusted', '1', true);
update mechanic_profiles set status = 'approved', online = true, cur_lat = 40.4, cur_lng = 49.86 where owner = 'b0000000-0000-0000-0000-00000000000b';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update mechanic_profiles set online = false where owner = auth.uid()$$) is null, 'go offline');
select pg_temp.ok((select cur_lat is null from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b'), 'live position cleared offline');

-- billing: pages open by subscription, not by review
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into subscriptions(owner,kind,status,paid_until) values (auth.uid(),'mechanic','active',now()+interval '1 year')$$) is not null, 'cannot grant self a subscription');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$select billing_apply('a0000000-0000-0000-0000-00000000000a')$$) like '%forbidden%', 'cannot apply billing of another user');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$select billing_grant('tok','o','b0000000-0000-0000-0000-00000000000b','ym_listing_vip_7d','vip',null,7,false)$$) like '%permission denied%', 'clients cannot call billing_grant');
insert into subscriptions(owner,kind,status,trial,paid_until)
  values ('b0000000-0000-0000-0000-00000000000b','mechanic','active',true,now()+interval '30 days')
  on conflict (owner,kind) do update set status = 'active', paid_until = excluded.paid_until;
select set_config('ym.trusted', '1', true);
update mechanic_profiles set status = 'unpaid' where owner = 'b0000000-0000-0000-0000-00000000000b';
select set_config('ym.trusted', '', true);
select billing_apply('b0000000-0000-0000-0000-00000000000b');
select pg_temp.ok((select status from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b') = 'approved', 'live subscription opens the page');
update subscriptions set status = 'canceled', paid_until = now() + interval '2 days' where owner = 'b0000000-0000-0000-0000-00000000000b';
select billing_apply('b0000000-0000-0000-0000-00000000000b');
select pg_temp.ok((select status from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b') = 'approved', 'canceled stays public until expiry');
update subscriptions set paid_until = now() - interval '1 day', status = 'on_hold' where owner = 'b0000000-0000-0000-0000-00000000000b';
select billing_apply('b0000000-0000-0000-0000-00000000000b');
select pg_temp.ok((select status = 'unpaid' and not online from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b'), 'lapsed subscription hides the page');
-- free mode (closed testing): every page opens without a subscription
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update app_settings set value = '{"on": true}' where key = 'free_mode'$$) is null
  and not public.free_mode(), 'only admins switch free mode');
update app_settings set value = '{"on": true}' where key = 'free_mode';
select pg_temp.ok((select status from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b') = 'approved', 'free mode opens unpaid pages');
update app_settings set value = '{"on": false}' where key = 'free_mode';
select pg_temp.ok((select status from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b') = 'unpaid', 'free mode off hides them again');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update mechanic_profiles set top_until = now() + interval '1 year' where owner = auth.uid()$$) like '%forbidden%', 'TOP is server-managed');
insert into subscriptions(owner,kind,status,paid_until)
  values ('a0000000-0000-0000-0000-00000000000a','tow','active',now()+interval '30 days') on conflict do nothing;
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into tow_profiles(owner,name,verified) values (auth.uid(),'Tow',false)$$) is null, 'tow insert');
select pg_temp.ok((select verified from tow_profiles where owner = 'a0000000-0000-0000-0000-00000000000a'), 'tow with a live subscription is public at once');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update tow_profiles set suspended = true where owner = auth.uid()$$) like '%forbidden%', 'suspension is admin-only');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from subscriptions$$) = '1', 'subscriptions: only own rows visible');

-- marketplace: VIP / boost only through verified purchases
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into listings(id,seller,type,title,price_azn,vip_until,bumped_at) values ('1a000000-0000-0000-0000-000000000001',auth.uid(),'moto','Honda',5000,now()+interval '1 year',now())$$) is null, 'listing insert');
select pg_temp.ok((select vip_until is null and bumped_at is null from listings where id = '1a000000-0000-0000-0000-000000000001'), 'insert cannot grant VIP');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update listings set vip_until = now() + interval '1 year' where seller = auth.uid()$$) like '%forbidden%', 'update cannot grant VIP');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update listings set price_azn = 4800 where seller = auth.uid()$$) is null, 'seller edits own listing');
select pg_temp.ok(billing_grant('t-vip-1','GPA.1','a0000000-0000-0000-0000-00000000000a','ym_listing_vip_7d','vip','1a000000-0000-0000-0000-000000000001',7,false) = 'granted', 'vip granted');
select pg_temp.ok((select vip_until between now() + interval '6 days' and now() + interval '8 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'vip lasts 7 days');
select pg_temp.ok(billing_grant('t-vip-1','GPA.1','a0000000-0000-0000-0000-00000000000a','ym_listing_vip_7d','vip','1a000000-0000-0000-0000-000000000001',7,false) = 'granted', 'same token is not granted twice');
select pg_temp.ok((select vip_until < now() + interval '8 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'replay did not extend VIP');
select pg_temp.ok(billing_grant('t-vip-2','GPA.2','a0000000-0000-0000-0000-00000000000a','ym_listing_vip_30d','vip','1a000000-0000-0000-0000-000000000001',30,false) = 'granted', 'second vip stacks');
select pg_temp.ok((select vip_until > now() + interval '36 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'vip periods add up');
select billing_void('t-vip-2');
select pg_temp.ok((select vip_until < now() + interval '8 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'refund takes the days back');
select pg_temp.ok(billing_grant('t-vip-3','GPA.3','b0000000-0000-0000-0000-00000000000b','ym_listing_vip_7d','vip','1a000000-0000-0000-0000-000000000001',7,false) = 'refunded', 'cannot buy VIP for a foreign listing');
select pg_temp.ok(billing_grant('t-top-1','GPA.4','b0000000-0000-0000-0000-00000000000b','ym_page_top_7d','top','3e000000-0000-0000-0000-000000000001',7,false) = 'granted', 'TOP for own page');
select pg_temp.ok((select top_until > now() from mechanic_profiles where id = '3e000000-0000-0000-0000-000000000001'), 'TOP applied');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select count(*) from play_purchases$$) = '2', 'purchases: only own rows visible');

-- admin moderation: unpublish / restore a listing
select set_config('ym.trusted', '1', true);
update profiles set is_admin = true where name = 'Carl';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.try_as('c0000000-0000-0000-0000-00000000000c',
  $$update listings set blocked = true where id = '1a000000-0000-0000-0000-000000000001'$$) is null, 'admin unpublishes a listing');
select pg_temp.ok((select blocked from listings where id = '1a000000-0000-0000-0000-000000000001'), 'listing is unpublished');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from listings where id = '1a000000-0000-0000-0000-000000000001'$$) = '0', 'unpublished listing hidden from others');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  $$select count(*) from listings where id = '1a000000-0000-0000-0000-000000000001'$$) = '1', 'seller still sees own unpublished listing');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c',
  $$select count(*) from listings where id = '1a000000-0000-0000-0000-000000000001'$$) = '1', 'admin sees unpublished listing');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update listings set blocked = false where id = '1a000000-0000-0000-0000-000000000001'$$) like '%forbidden%', 'seller cannot republish');
select pg_temp.ok(pg_temp.try_as('c0000000-0000-0000-0000-00000000000c',
  $$update listings set blocked = false where id = '1a000000-0000-0000-0000-000000000001'$$) is null, 'admin restores a listing');
select set_config('ym.trusted', '1', true);
update profiles set is_admin = false where name = 'Carl';
select set_config('ym.trusted', '', true);

-- blocked seller: listings disappear for others, come back on unblock
select set_config('ym.trusted', '1', true);
update profiles set blocked = true where id = 'a0000000-0000-0000-0000-00000000000a';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from listings where id = '1a000000-0000-0000-0000-000000000001'$$) = '0', 'blocked seller listing hidden');
select set_config('ym.trusted', '1', true);
update profiles set blocked = false where id = 'a0000000-0000-0000-0000-00000000000a';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from listings where id = '1a000000-0000-0000-0000-000000000001'$$) = '1', 'unblocked seller listing back');

-- one mechanic page per account
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into mechanic_profiles(owner,kind) values (auth.uid(),'garage')$$) is not null, 'second mechanic page rejected');

-- support-only session revoke
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$select public.revoke_sessions(auth.uid())$$) like '%permission denied%', 'clients cannot revoke sessions');

-- storage
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into storage.objects(bucket_id,name,owner) values ('avatars','b0000000-0000-0000-0000-00000000000b/x.jpg',auth.uid())$$) is not null, 'foreign folder upload blocked');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into storage.objects(bucket_id,name,owner) values ('avatars','a0000000-0000-0000-0000-00000000000a/x.jpg',auth.uid())$$) is null, 'own folder upload');

-- device tokens
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into device_tokens(token,user_id) values ('t1','b0000000-0000-0000-0000-00000000000b')$$) is not null, 'cannot register token for others');

-- v8: one mechanic + one tow per SOS
select set_config('ym.trusted', '1', true);
update mechanic_profiles set status = 'approved' where owner = 'b0000000-0000-0000-0000-00000000000b';
insert into mechanic_profiles(owner,kind,status) values ('c0000000-0000-0000-0000-00000000000c','mobile','approved');
update tow_profiles set verified = true, suspended = false where owner = 'a0000000-0000-0000-0000-00000000000a';
update listings set blocked = false where id = '1a000000-0000-0000-0000-000000000001';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into sos_events(id,sender,problem_id,problem_ids,geom) values ('5d000000-0000-0000-0000-000000000001', auth.uid(),'tire','{tire,chain}','SRID=4326;POINT(49.86 40.40)')$$) is null, 'dave sos');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select sos_respond('5d000000-0000-0000-0000-000000000001')$$) = 'ok', 'first mechanic takes the sos');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select sos_respond('5d000000-0000-0000-0000-000000000001')$$) = 'taken', 'second mechanic is turned away');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select respond_to_sos('5d000000-0000-0000-0000-000000000001')$$) = 'false', 'old rpc follows the same rule');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select sos_respond('5d000000-0000-0000-0000-000000000001')$$) = 'ok', 'tow takes its own slot');
select pg_temp.ok((select mech_taken = 'b0000000-0000-0000-0000-00000000000b' and tow_taken = 'a0000000-0000-0000-0000-00000000000a' from sos_events where id = '5d000000-0000-0000-0000-000000000001'), 'slots recorded');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select mech_taken::text from nearby_sos(40.40, 49.86, 5) where id = '5d000000-0000-0000-0000-000000000001'$$) = 'b0000000-0000-0000-0000-00000000000b', 'feed tells other mechanics');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$update sos_events set mech_taken = null where id = '5d000000-0000-0000-0000-000000000001'$$) like '%forbidden%', 'sender cannot free a slot');

-- v8: chats
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select open_chat('sos', '5d000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-00000000000b')::text$$)
  = pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select open_chat('sos', '5d000000-0000-0000-0000-000000000001')::text$$), 'sos chat: both sides reach one chat');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d', $$select open_chat('sos', '5d000000-0000-0000-0000-000000000001', 'd0000000-0000-0000-0000-00000000000d')$$) like '%forbidden%', 'sender needs a real responder');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into chat_messages(chat,sender,text) select id, auth.uid(), 'Еду, 5 минут' from chats where kind = 'sos'$$) is null, 'responder writes');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select count(*) from chat_messages$$) = '1', 'sender reads the message');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select count(*) from chat_messages$$) = '0', 'outsider reads nothing');
select pg_temp.ok(pg_temp.try_as('c0000000-0000-0000-0000-00000000000c',
  $$insert into chat_messages(chat,sender,text) select id, auth.uid(), 'x' from chats where kind = 'sos'$$) is null, 'outsider insert sees no chat');
select pg_temp.ok((select count(*) from chat_messages) = 1, 'outsider cannot post');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into chat_messages(chat,sender,text) select id, 'b0000000-0000-0000-0000-00000000000b', 'fake' from chats where kind = 'sos'$$) is not null, 'cannot post as someone else');
select pg_temp.ok((select last_text = 'Еду, 5 минут' and last_sender = 'b0000000-0000-0000-0000-00000000000b' from chats where kind = 'sos'), 'chat preview updated');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select peer_name from my_chats()$$) = 'Bob', 'my chats show the peer');
select pg_temp.ok((select count(*) from net.calls where body->>'table' = 'chat_messages') = 1, 'message webhook');

-- leaving frees the slot for the next mechanic
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$delete from sos_responders where sos = '5d000000-0000-0000-0000-000000000001' and rider = auth.uid()$$) is null, 'mechanic leaves');
select pg_temp.ok((select mech_taken is null from sos_events where id = '5d000000-0000-0000-0000-000000000001'), 'slot freed');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select sos_respond('5d000000-0000-0000-0000-000000000001')$$) = 'ok', 'next mechanic takes it');

-- support + listing chats
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d', $$select open_chat('support')$$) is null, 'support chat opened');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into chat_messages(chat,sender,text) select id, auth.uid(), 'Помогите' from chats where kind = 'support'$$) is null, 'support message');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select open_chat('support')::text$$)
  = (select id::text from chats where kind = 'support' and a = 'd0000000-0000-0000-0000-00000000000d'), 'one support chat per user');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select count(*) from my_chats(true)$$) = '0', 'support inbox is admin-only');
select set_config('ym.trusted', '1', true);
update profiles set is_admin = true where name = 'Carl';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select peer_name from my_chats(true)$$) = 'D', 'admin sees the support inbox');
select pg_temp.ok(pg_temp.try_as('c0000000-0000-0000-0000-00000000000c',
  $$insert into chat_messages(chat,sender,text) select id, auth.uid(), 'Слушаем' from chats where kind = 'support'$$) is null, 'admin answers');
select set_config('ym.trusted', '1', true);
update profiles set is_admin = false where name = 'Carl';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b', $$select open_chat('listing', '1a000000-0000-0000-0000-000000000001')$$) is null, 'buyer writes to the seller');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a', $$select open_chat('listing', '1a000000-0000-0000-0000-000000000001')$$) like '%forbidden%', 'no chat with yourself');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b', $$select open_chat('order', '0a000000-0000-0000-0000-000000000099')$$) like '%forbidden%', 'order chat needs the order');

-- orders: taken reaches other mechanics
select set_config('ym.trusted', '1', true);
insert into mechanic_orders(id,rider,problem_id,geom,status) values
  ('0a000000-0000-0000-0000-000000000077','d0000000-0000-0000-0000-00000000000d','tire','SRID=4326;POINT(49.86 40.40)','searching');
update mechanic_orders set status = 'accepted', mechanic = (select id from mechanic_profiles where owner = 'c0000000-0000-0000-0000-00000000000c')
 where id = '0a000000-0000-0000-0000-000000000077';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select count(*) from orders_taken where id = '0a000000-0000-0000-0000-000000000077'$$) = '1', 'mechanics learn the order is taken');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select count(*) from orders_taken$$) = '0', 'riders do not');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select open_chat('order', '0a000000-0000-0000-0000-000000000077')::text$$)
  = pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select open_chat('order', '0a000000-0000-0000-0000-000000000077')::text$$), 'order chat rider ↔ mechanic');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b', $$select open_chat('order', '0a000000-0000-0000-0000-000000000077')$$) like '%forbidden%', 'other mechanic cannot join');

-- listing comments
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into listing_comments(listing,author,text) values ('1a000000-0000-0000-0000-000000000001', auth.uid(), 'Торг уместен?')$$) is null, 'comment posted');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select author_name from listing_comments_of('1a000000-0000-0000-0000-000000000001')$$) = 'Bob', 'comments with author names');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into listing_comments(listing,author,text) values ('1a000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-00000000000b', 'fake')$$) is not null, 'cannot comment as someone else');
select pg_temp.try_as('d0000000-0000-0000-0000-00000000000d', $$delete from listing_comments$$);
select pg_temp.ok((select count(*) from listing_comments) = 1, 'others cannot delete comments');
select pg_temp.try_as('a0000000-0000-0000-0000-00000000000a', $$delete from listing_comments$$);
select pg_temp.ok((select count(*) from listing_comments) = 0, 'seller removes comments');

-- v9: 30-day boost through verified purchases only
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update listings set boost_until = now() + interval '1 year' where seller = auth.uid()$$) like '%forbidden%', 'update cannot grant a boost');
select pg_temp.ok(billing_grant('t-boost-1','GPA.11','a0000000-0000-0000-0000-00000000000a','ym_listing_boost','boost','1a000000-0000-0000-0000-000000000001',30,false) = 'granted', 'boost granted');
select pg_temp.ok((select boost_until between now() + interval '29 days' and now() + interval '31 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'boost lasts 30 days');
select pg_temp.ok(billing_grant('t-boost-2','GPA.12','a0000000-0000-0000-0000-00000000000a','ym_listing_boost','boost','1a000000-0000-0000-0000-000000000001',0,false) = 'granted', 'boost from an old billing function');
select pg_temp.ok((select boost_until > now() + interval '59 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'boosts add up (0 days = 30)');
select billing_void('t-boost-2');
select pg_temp.ok((select boost_until < now() + interval '31 days' from listings where id = '1a000000-0000-0000-0000-000000000001'), 'refunded boost is taken back');

-- v9: calls reach mechanics on call who serve the engine
select set_config('ym.trusted', '1', true);
update mechanic_profiles set online = true, cur_lat = 40.40, cur_lng = 49.86, kind = 'mobile', services = '{petrol}'
 where owner = 'b0000000-0000-0000-0000-00000000000b';
insert into mechanic_orders(id,rider,problem_id,problem_ids,geom,status) values
  ('0a000000-0000-0000-0000-0000000000e1',null,'electric','{electric}','SRID=4326;POINT(49.861 40.401)','searching'),
  ('0a000000-0000-0000-0000-0000000000e2',null,'petrol','{petrol}','SRID=4326;POINT(49.861 40.401)','searching');
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select string_agg(problem_id, ',' order by problem_id) from open_orders_near(40.40, 49.86, 10) where problem_id in ('petrol','electric')$$) = 'petrol', 'petrol mechanic sees petrol calls only');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from open_orders_near(40.40, 49.86, 10) where problem_id = 'tire'$$) = '1', 'calls from before engine types reach everyone');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select claim_order('0a000000-0000-0000-0000-0000000000e1', (select id from mechanic_profiles where owner = auth.uid()))::text$$) = 'false', 'cannot take an electric call');
select set_config('ym.trusted', '1', true);
update mechanic_profiles set kind = 'garage', services = '{}' where owner = 'b0000000-0000-0000-0000-00000000000b';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from open_orders_near(40.40, 49.86, 10)$$) = '0', 'workshops get no calls');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select claim_order('0a000000-0000-0000-0000-0000000000e2', (select id from mechanic_profiles where owner = auth.uid()))::text$$) = 'false', 'workshop cannot take a call');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update mechanic_profiles set online = true where owner = auth.uid()$$) is null, 'workshop toggles online');
select pg_temp.ok((select not online from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b'), 'workshop is never online for calls');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update mechanic_profiles set kind = 'both', online = true, cur_lat = 40.40, cur_lng = 49.86 where owner = auth.uid()$$) is null, 'turn call-outs on');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select count(*) from open_orders_near(40.40, 49.86, 10) where problem_id in ('petrol','electric')$$) = '2', 'page without engine types serves both');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b',
  $$select claim_order('0a000000-0000-0000-0000-0000000000e1', (select id from mechanic_profiles where owner = auth.uid()))::text$$) = 'true', 'takes the electric call');

-- v9: forum
select pg_temp.ok(pg_temp.try_as(null, $$select * from forum_posts$$) is not null
  or (select count(*) from forum_posts) = 0, 'anon reads nothing');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into forum_posts(id,author,cat,title,body,votes,replies) values ('f0000000-0000-0000-0000-000000000001',auth.uid(),'repair','Не заводится на холоде','Свеча новая',100,9)$$) is null, 'post created');
select pg_temp.ok((select votes = 0 and replies = 0 from forum_posts where id = 'f0000000-0000-0000-0000-000000000001'), 'counters forced to 0');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into forum_posts(author,cat,title) values (auth.uid(),'repair','abc')$$) like '%forum_posts_title_check%', 'title too short');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into forum_posts(author,cat,title) values ('a0000000-0000-0000-0000-00000000000a','repair','Чужой пост')$$) is not null, 'cannot post as someone else');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into forum_replies(id,post,author,text) values ('f1000000-0000-0000-0000-000000000001','f0000000-0000-0000-0000-000000000001',auth.uid(),'Почистите карбюратор')$$) is null, 'mechanic answers');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into forum_replies(id,post,parent,author,text) values ('f1000000-0000-0000-0000-000000000002','f0000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000001',auth.uid(),'+1')$$) is null, 'reply to an answer');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into forum_replies(id,post,parent,author,text) values ('f1000000-0000-0000-0000-000000000003','f0000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000002',auth.uid(),'Спасибо')$$) is null, 'reply to a reply');
select pg_temp.ok((select parent from forum_replies where id = 'f1000000-0000-0000-0000-000000000003') = 'f1000000-0000-0000-0000-000000000001', 'one level deep');
select pg_temp.ok((select replies from forum_posts where id = 'f0000000-0000-0000-0000-000000000001') = 3, 'reply counter');
select pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update forum_posts set best_reply = 'f1000000-0000-0000-0000-000000000001'$$);
select pg_temp.ok((select best_reply is null from forum_posts where id = 'f0000000-0000-0000-0000-000000000001'), 'only the author marks the best answer');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update forum_posts set best_reply = gen_random_uuid() where id = 'f0000000-0000-0000-0000-000000000001'$$) like '%forbidden%', 'best answer must belong to the post');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update forum_posts set best_reply = 'f1000000-0000-0000-0000-000000000001' where id = 'f0000000-0000-0000-0000-000000000001'$$) is null, 'author marks the best answer');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$update forum_posts set votes = 50 where id = 'f0000000-0000-0000-0000-000000000001'$$) like '%forbidden%', 'votes are server-managed');
select pg_temp.ok(pg_temp.try_as('d0000000-0000-0000-0000-00000000000d',
  $$insert into forum_votes(user_id,target,kind,value) values (auth.uid(),'f0000000-0000-0000-0000-000000000001','post',1)$$) is not null, 'no direct votes');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select forum_vote('f0000000-0000-0000-0000-000000000001','post',1)::text$$) = '1', 'upvote');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select forum_vote('f0000000-0000-0000-0000-000000000001','post',1)::text$$) = '1', 'same vote twice counts once');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select forum_vote('f0000000-0000-0000-0000-000000000001','post',-1)::text$$) = '-1', 'switch to downvote');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select forum_vote('f1000000-0000-0000-0000-000000000001','reply',1)::text$$) = '1', 'vote on an answer');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select forum_vote('f0000000-0000-0000-0000-000000000001','post',0)::text$$) = '0', 'clear the vote');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d',
  $$select author_name || ':' || (author_usta is null) || ':' || usta_replied from forum_feed()$$) = 'Alice B:true:true', 'feed: names, usta answered');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d',
  $$select count(*) from forum_thread('f0000000-0000-0000-0000-000000000001') where author_usta is not null$$) = '1', 'thread: usta badge');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select count(*) from forum_feed(p_q => 'холоде')$$) = '1', 'search');
select pg_temp.ok(pg_temp.val_as('d0000000-0000-0000-0000-00000000000d', $$select count(*) from forum_feed(p_mine => true)$$) = '0', 'my posts only');
select pg_temp.try_as('d0000000-0000-0000-0000-00000000000d', $$delete from forum_posts$$);
select pg_temp.ok((select count(*) from forum_posts) = 1, 'others cannot delete a post');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$delete from forum_replies where id = 'f1000000-0000-0000-0000-000000000001'$$) is null, 'author deletes own answer');
select pg_temp.ok((select replies = 0 and best_reply is null from forum_posts where id = 'f0000000-0000-0000-0000-000000000001'), 'answers under it go too, counter and best answer follow');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$delete from forum_posts where id = 'f0000000-0000-0000-0000-000000000001'$$) is null, 'author deletes the post');
select pg_temp.ok((select count(*) from forum_votes) = 0, 'votes go with it');

-- fleets: owner sees only own couriers; couriers see only the board
-- Bob owns a fleet; Alice joins with its code; Carl stays outside.
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b', $$select fleet_create('Bob Kuryer')$$) is null, 'fleet created');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b', $$select fleet_create('Again')$$) like '%fleet_exists%', 'one fleet per owner');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select fleet_join('nope') is null$$) = 'true', 'wrong code: null');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a',
  format('select fleet_join(%L) is not null', (select lower(code) from fleets)))::boolean, 'courier joins with the code');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select fleet_mine()->>'role'$$) = 'courier', 'courier role');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select (fleet_mine()->>'members')$$) = '1', 'owner sees member count');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a', $$select fleet_ping(40.40, 49.86, 30, 1.2)$$) is null, 'first ping');
select pg_temp.ok((select km from fleet_days) = 0.5, 'first ping km capped');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a', $$select fleet_ping(40.41, 49.87, 30, 50)$$) is null, 'second ping');
select pg_temp.ok((select km from fleet_days) < 1, 'km jump capped by time');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select count(*) from fleet_live_list() where lat is not null and on_shift$$) = '1', 'owner sees courier on the map');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select count(*) from fleet_live_list()$$) = '0', 'outsider sees no courier');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select count(*) from fleet_live_list()$$) = '0', 'courier cannot see positions');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select count(*) from fleet_board(7)$$) = '1', 'courier sees the board');
select pg_temp.ok(pg_temp.val_as('c0000000-0000-0000-0000-00000000000c', $$select count(*) from fleet_board(7)$$) = '0', 'outsider sees no board');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a', $$select * from fleet_live$$) like '%permission denied%', 'no direct table access');
select pg_temp.ok(pg_temp.try_as('c0000000-0000-0000-0000-00000000000c', $$select fleet_sos_targets(gen_random_uuid())$$) like '%permission denied%', 'push targets are server-only');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a', $$select fleet_shift(false)$$) is null, 'shift off');
select pg_temp.ok(pg_temp.val_as('b0000000-0000-0000-0000-00000000000b', $$select count(*) from fleet_live_list() where lat is not null$$) = '0', 'off shift: position hidden');
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b', $$select fleet_kick('a0000000-0000-0000-0000-00000000000a')$$) is null, 'owner removes courier');
select pg_temp.ok(pg_temp.val_as('a0000000-0000-0000-0000-00000000000a', $$select fleet_mine()->>'role'$$) = 'none', 'removed courier is out');

-- housekeeping
select public.expire_stale();
rollback;
