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

-- mechanic approval + reviews
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$insert into mechanic_profiles(id,owner,kind,status,rating) values ('3e000000-0000-0000-0000-000000000001',auth.uid(),'mobile','approved',5)$$) is null, 'mechanic insert');
select pg_temp.ok((select status from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b') = 'review', 'cannot self-approve');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into reviews(author,target_mechanic,stars) values (auth.uid(),'3e000000-0000-0000-0000-000000000001',1)$$) is not null, 'review without closed order blocked');
select set_config('ym.trusted', '1', true);
update mechanic_profiles set status = 'approved', online = true, cur_lat = 40.4, cur_lng = 49.86 where owner = 'b0000000-0000-0000-0000-00000000000b';
select set_config('ym.trusted', '', true);
select pg_temp.ok(pg_temp.try_as('b0000000-0000-0000-0000-00000000000b',
  $$update mechanic_profiles set online = false where owner = auth.uid()$$) is null, 'go offline');
select pg_temp.ok((select cur_lat is null from mechanic_profiles where owner = 'b0000000-0000-0000-0000-00000000000b'), 'live position cleared offline');

-- storage
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into storage.objects(bucket_id,name,owner) values ('avatars','b0000000-0000-0000-0000-00000000000b/x.jpg',auth.uid())$$) is not null, 'foreign folder upload blocked');
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into storage.objects(bucket_id,name,owner) values ('avatars','a0000000-0000-0000-0000-00000000000a/x.jpg',auth.uid())$$) is null, 'own folder upload');

-- device tokens
select pg_temp.ok(pg_temp.try_as('a0000000-0000-0000-0000-00000000000a',
  $$insert into device_tokens(token,user_id) values ('t1','b0000000-0000-0000-0000-00000000000b')$$) is not null, 'cannot register token for others');

-- housekeeping
select public.expire_stale();
rollback;
