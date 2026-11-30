begin;
set local search_path=public,extensions;
create temporary table pnc_test_tap(line text);
create extension if not exists pgtap with schema extensions;
select extensions.plan(31);

-- Test fixtures are transaction-local. These are not production seed accounts.
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_user_meta_data) values
('11111111-1111-4111-8111-111111111111','authenticated','authenticated','consumer@pnc-test.invalid',now(),'{"display_name":"Test Consumer","terms_accepted":true,"terms_version":"2026-10-06"}'),
('22222222-2222-4222-8222-222222222222','authenticated','authenticated','provider@pnc-test.invalid',now(),'{"display_name":"Test Provider","terms_accepted":true,"terms_version":"2026-10-06"}');
insert into auth.sessions(id,user_id,created_at,updated_at) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',now(),now()),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222',now(),now());
insert into private.provider_applications(user_id,legal_name,identity_number,permission_description,status) values('22222222-2222-4222-8222-222222222222','Test Provider','TEST-123','Test-only permission evidence.','approved');
insert into private.policy_versions(id,approved,fee_basis_points,cancellation_fine_minor,approved_by,reason) values('33333333-3333-4333-8333-333333333333',true,500,20000,'22222222-2222-4222-8222-222222222222','Explicit test policy; never a production default.');
insert into private.vehicles(id,user_id,label,category,electric) values('44444444-4444-4444-8444-444444444444','11111111-1111-4111-8111-111111111111','Test car','car',false);
insert into private.resources(id,owner_id,label,kind,capacity,opening) values('55555555-5555-4555-8555-555555555555','22222222-2222-4222-8222-222222222222','Test bay','parking',1,'[{"weekday":0,"start_minute":0,"end_minute":1440},{"weekday":1,"start_minute":0,"end_minute":1440},{"weekday":2,"start_minute":0,"end_minute":1440},{"weekday":3,"start_minute":0,"end_minute":1440},{"weekday":4,"start_minute":0,"end_minute":1440},{"weekday":5,"start_minute":0,"end_minute":1440},{"weekday":6,"start_minute":0,"end_minute":1440}]');
insert into private.listings(id,owner_id,active) values('66666666-6666-4666-8666-666666666666','22222222-2222-4222-8222-222222222222',true);
insert into private.listing_revisions(id,listing_id,version,title,description,service_type,address,location,vehicle_types,rate_minor,unit_minutes,status) values('77777777-7777-4777-8777-777777777777','66666666-6666-4666-8666-666666666666',1,'Test parking','Parking fixture for database tests only.','parking','Test address in Lahore',extensions.st_setsrid(extensions.st_makepoint(74.3587,31.5204),4326)::extensions.geography,array['car'],10000,60,'approved');
update private.listings set approved_revision_id='77777777-7777-4777-8777-777777777777';
insert into private.listing_resources(revision_id,resource_id) values('77777777-7777-4777-8777-777777777777','55555555-5555-4555-8555-555555555555');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
insert into pnc_test_tap select extensions.is(private.require_user(),'11111111-1111-4111-8111-111111111111'::uuid,'Verified live session authorises its account');
create temporary table fixture as select public.pnc_mutate('quote',jsonb_build_object('listing_id','66666666-6666-4666-8666-666666666666','vehicle_id','44444444-4444-4444-8444-444444444444','starts_at',now()+interval '1 day','ends_at',now()+interval '1 day 1 hour'),gen_random_uuid()) quote;
insert into pnc_test_tap select extensions.is((select (quote->>'amount_minor')::bigint from fixture),10000::bigint,'Server quote retains exact minor-unit amount');
alter table fixture add column booking jsonb;
update fixture set booking=public.pnc_mutate('request_booking',jsonb_build_object('quote_id',quote->>'id'),'88888888-8888-4888-8888-888888888888');
insert into pnc_test_tap select extensions.is((select booking->>'status' from fixture),'pending','Consumer request begins pending');
insert into pnc_test_tap select extensions.is((select public.pnc_mutate('request_booking',jsonb_build_object('quote_id',quote->>'id'),'88888888-8888-4888-8888-888888888888')->>'id' from fixture),(select booking->>'id' from fixture),'Transport retry returns the original booking');
insert into pnc_test_tap select extensions.is((select count(*) from private.claims),1::bigint,'Retry creates only one resource claim');
insert into pnc_test_tap select extensions.is(private.peak_occupancy('55555555-5555-4555-8555-555555555555',now()+interval '1 day',now()+interval '1 day 1 hour'),1,'Pending held booking consumes capacity');
insert into pnc_test_tap select extensions.ok(not exists(select 1 from private.obligations),'Pending request creates no payment obligation');
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
update fixture set booking=public.pnc_mutate('approve_booking',jsonb_build_object('id',booking->>'id'),gen_random_uuid());
insert into pnc_test_tap select extensions.is((select booking->>'status' from fixture),'confirmed','Provider approval confirms booking');
insert into pnc_test_tap select extensions.ok(not exists(select 1 from private.obligations),'Confirmed reservation still creates no payment obligation');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
update fixture set booking=public.pnc_mutate('cancel_booking',jsonb_build_object('id',booking->>'id','reason','Consumer cancellation for test.'),gen_random_uuid());
insert into pnc_test_tap select extensions.is((select consecutive_strikes from private.profiles where id='11111111-1111-4111-8111-111111111111'),1,'Confirmed consumer cancellation adds one strike');
insert into pnc_test_tap select extensions.is(private.peak_occupancy('55555555-5555-4555-8555-555555555555',now()+interval '1 day',now()+interval '1 day 1 hour'),0,'Cancellation releases shared capacity');

-- Two more independently confirmed consumer cancellations trigger one episode.
do $$ declare i integer;q jsonb;b jsonb;begin
 for i in 1..2 loop
  perform set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
  q:=public.pnc_mutate('quote',jsonb_build_object('listing_id','66666666-6666-4666-8666-666666666666','vehicle_id','44444444-4444-4444-8444-444444444444','starts_at',now()+interval '1 day','ends_at',now()+interval '1 day 1 hour'),gen_random_uuid());
  b:=public.pnc_mutate('request_booking',jsonb_build_object('quote_id',q->>'id'),gen_random_uuid());
  perform set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
  b:=public.pnc_mutate('approve_booking',jsonb_build_object('id',b->>'id'),gen_random_uuid());
  perform set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
  perform public.pnc_mutate('cancel_booking',jsonb_build_object('id',b->>'id','reason','Qualifying test cancellation.'),gen_random_uuid());
 end loop;
end $$;
insert into pnc_test_tap select extensions.is((select consecutive_strikes from private.profiles where id='11111111-1111-4111-8111-111111111111'),3,'Three qualifying cancellations set the meter to three');
insert into pnc_test_tap select extensions.is((select count(*) from private.restrictions where active and reason='cancellation'),1::bigint,'Three cancellations create one active restriction');
insert into pnc_test_tap select extensions.is((select count(*) from private.obligations where purpose='fine'),1::bigint,'One episode creates exactly one fine');
insert into pnc_test_tap select extensions.throws_ok($q$select private.require_new_activity('11111111-1111-4111-8111-111111111111')$q$,'P0001','BOOKING_RESTRICTED: Resolve your active restriction before making a new booking.','Active restriction prevents new bookings');
create temporary table payment_fixture as select public.pnc_mutate('start_payment',jsonb_build_object('obligation_id',(select id from private.obligations where purpose='fine'),'provider','jazzcash'),gen_random_uuid()) attempt;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into pnc_test_tap select extensions.throws_ok($q$select public.pnc_system('payment_verified',(select jsonb_build_object('id',attempt->>'id','provider','jazzcash','reference',attempt->>'reference','amount_minor',1,'currency','PKR','environment','sandbox','authenticated',true,'status','paid','evidence_digest',repeat('a',64)) from payment_fixture))$q$,'P0001','PAYMENT_MISMATCH: Authenticated gateway evidence does not match this attempt.','Mismatched verified bank amount cannot clear a restriction');
select public.pnc_system('payment_verified',(select jsonb_build_object('id',attempt->>'id','provider','jazzcash','reference',attempt->>'reference','amount_minor',20000,'currency','PKR','environment','sandbox','authenticated',true,'status','paid','evidence_digest',repeat('a',64)) from payment_fixture));
insert into pnc_test_tap select extensions.ok(not exists(select 1 from private.restrictions where active and reason='cancellation'),'Verified fine payment clears its related restriction');
insert into pnc_test_tap select extensions.is((select consecutive_strikes from private.profiles where id='11111111-1111-4111-8111-111111111111'),0,'Verified fine payment resets the counter');
select public.pnc_system('payment_verified',(select jsonb_build_object('id',attempt->>'id','provider','jazzcash','reference',attempt->>'reference','amount_minor',20000,'currency','PKR','environment','sandbox','authenticated',true,'status','paid','evidence_digest',repeat('a',64)) from payment_fixture));
insert into pnc_test_tap select extensions.is((select count(*) from private.payment_attempts where status='paid'),1::bigint,'Replayed verified payment preserves one paid attempt');
-- A late success on a previously failed attempt is a real excess charge,
-- not an unknown outcome. Refunding it must preserve the original payment.
create temporary table duplicate_fixture as
 select gen_random_uuid() id,(attempt->>'obligation_id')::uuid obligation_id from payment_fixture;
insert into private.payment_attempts(id,obligation_id,consumer_id,provider,reference,amount_minor,environment,status)
 select id,obligation_id,'11111111-1111-4111-8111-111111111111','jazzcash','T-DUPLICATE-TEST',20000,'sandbox','failed' from duplicate_fixture;
select public.pnc_system('payment_verified',(select jsonb_build_object('id',id,'provider','jazzcash','reference','T-DUPLICATE-TEST','amount_minor',20000,'currency','PKR','environment','sandbox','authenticated',true,'status','paid','evidence_digest',repeat('b',64)) from duplicate_fixture));
insert into pnc_test_tap select extensions.is((select a.status from private.payment_attempts a join duplicate_fixture d on d.id=a.id),'paid','A verified second bank charge retains its actual paid state');
insert into pnc_test_tap select extensions.ok((select a.duplicate_charge from private.payment_attempts a join duplicate_fixture d on d.id=a.id),'The excess charge is explicitly marked for refund investigation');
insert into pnc_test_tap select extensions.is((select count(*) from private.payment_attempts where status='paid'),2::bigint,'Both actual bank charges remain recorded');
insert into pnc_test_tap select extensions.is((select status from private.obligations where purpose='fine'),'paid','The excess charge does not change original fine fulfilment');
select public.pnc_system('payment_verified',(select jsonb_build_object('id',id,'provider','jazzcash','reference','T-DUPLICATE-TEST','amount_minor',20000,'currency','PKR','environment','sandbox','authenticated',true,'status','reversed','evidence_digest',repeat('c',64)) from duplicate_fixture));
insert into pnc_test_tap select extensions.is((select a.status from private.payment_attempts a join duplicate_fixture d on d.id=a.id),'reversed','A verified excess-charge refund is retained');
insert into pnc_test_tap select extensions.is((select status from private.obligations where purpose='fine'),'paid','Refunding the excess charge preserves the original paid fine');
insert into pnc_test_tap select extensions.ok(not exists(select 1 from private.restrictions where active and reason='cancellation'),'Excess-charge refund does not reinstate the cleared restriction');
select public.pnc_system('payment_verified',(select jsonb_build_object('id',attempt->>'id','provider','jazzcash','reference',attempt->>'reference','amount_minor',20000,'currency','PKR','environment','sandbox','authenticated',true,'status','reversed','evidence_digest',repeat('d',64)) from payment_fixture));
insert into pnc_test_tap select extensions.is((select status from private.obligations where purpose='fine'),'due','Reversing the original fine restores the unpaid obligation');
insert into pnc_test_tap select extensions.is((select count(*) from private.restrictions where active and reason='cancellation'),1::bigint,'Original fine reversal reinstates exactly one related restriction');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
insert into pnc_test_tap select extensions.throws_ok($q$select public.pnc_read('booking','{"id":"99999999-9999-4999-8999-999999999999"}')$q$,'42501','FORBIDDEN: This booking is not yours.','Unowned booking read is forbidden');
insert into pnc_test_tap select extensions.throws_ok($q$select private.require_admin()$q$,'42501','FORBIDDEN: Administrator access is required.','Consumer cannot become administrator through claims');
delete from auth.sessions where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
insert into pnc_test_tap select extensions.throws_ok($q$select public.pnc_read('me')$q$,'28000','SESSION_REVOKED: Sign in again.','Revoked sessions cannot read private records');
insert into pnc_test_tap select * from extensions.finish();
do $verify$ declare passed integer; failures text; begin
 select count(*) into passed from pnc_test_tap where line ~ '^ok [0-9]+';
 select string_agg(line,E'\n') into failures from pnc_test_tap where line ~ '^not ok' or line like '# Looks like%' or line like '# Failed%';
 if passed<>31 or failures is not null then raise exception 'DATABASE_TEST_FAILED: expected 31 passing assertions, got %. %',passed,coalesce(failures,''); end if;
end $verify$;
rollback;
select jsonb_build_object('suite','booking_payment_lifecycle','passed',31,'failed',0,'fixtures_rolled_back',true) as verified_database_test;
