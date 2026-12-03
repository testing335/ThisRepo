-- Isolated PostgreSQL regression for direct payment confirmations, upgrade safeguards,
-- turnaround buffer retention, closure guards, and atomic file/retention controls.
begin;
create extension if not exists pgtap with schema extensions;
select extensions.no_plan();

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_user_meta_data) values
('11111111-1111-4111-8111-111111111111','authenticated','authenticated','consumer-dp@pnc-test.invalid',now(),'{"display_name":"Test Consumer","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}'),
('22222222-2222-4222-8222-222222222222','authenticated','authenticated','provider-dp@pnc-test.invalid',now(),'{"display_name":"Test Provider","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}'),
('33333333-3333-4333-8333-333333333333','authenticated','authenticated','admin-dp@pnc-test.invalid',now(),'{"display_name":"Test Admin","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}');
insert into auth.sessions(id,user_id,created_at,updated_at) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',now(),now()),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222',now(),now()),
('cccccccc-cccc-4ccc-8ccc-cccccccccccc','33333333-3333-4333-8333-333333333333',now(),now());
insert into private.admin_roles(user_id) values('33333333-3333-4333-8333-333333333333');
insert into private.provider_applications(id,user_id,legal_name,identity_number,permission_description,status)
values('22222222-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','Test Provider','TEST-123','Test-only permission evidence.','approved');
insert into private.provider_application_revisions(application_id,revision,legal_name,identity_number,permission_description,status)
values('22222222-1111-4111-8111-111111111111',1,'Test Provider','TEST-123','Test-only permission evidence.','approved');
insert into private.policy_versions(id,approved,fee_basis_points,cancellation_fine_minor,turnaround_minutes,terms_version,privacy_version,approved_by,reason)
values('44444444-4444-4444-8444-444444444444',true,0,20000,15,'2026-12-02','2026-12-02','33333333-3333-4333-8333-333333333333','Direct payment test policy with 15-minute turnaround.');
insert into private.vehicles(id,user_id,label,category,electric)
values('55555555-5555-4555-8555-555555555555','11111111-1111-4111-8111-111111111111','Test car','car',false);
insert into private.resources(id,owner_id,label,kind,capacity,opening)
values('66666666-6666-4666-8666-666666666666','22222222-2222-4222-8222-222222222222','Test bay','parking',1,
 '[{"weekday":0,"start_minute":0,"end_minute":1440},{"weekday":1,"start_minute":0,"end_minute":1440},{"weekday":2,"start_minute":0,"end_minute":1440},{"weekday":3,"start_minute":0,"end_minute":1440},{"weekday":4,"start_minute":0,"end_minute":1440},{"weekday":5,"start_minute":0,"end_minute":1440},{"weekday":6,"start_minute":0,"end_minute":1440}]');
insert into private.listings(id,owner_id,active) values('77777777-7777-4777-8777-777777777777','22222222-2222-4222-8222-222222222222',true);
insert into private.listing_revisions(id,listing_id,version,title,description,service_type,address,location,vehicle_types,rate_minor,unit_minutes,status)
values('88888888-8888-4888-8888-888888888888','77777777-7777-4777-8777-777777777777',1,'Test bay','Direct payment fixture.','parking','Gulberg III, Lahore',
 extensions.st_setsrid(extensions.st_makepoint(74.3587,31.5204),4326)::extensions.geography,array['car'],10000,60,'approved');
update private.listings set approved_revision_id='88888888-8888-4888-8888-888888888888' where id='77777777-7777-4777-8777-777777777777';
insert into private.listing_resources(revision_id,resource_id) values('88888888-8888-4888-8888-888888888888','66666666-6666-4666-8666-666666666666');

-- 1. Complete a booking and verify turnaround buffer remains reserved after completion (#59).
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
create temporary table dp_fixture as
select public.pnc_mutate('quote',jsonb_build_object('listing_id','77777777-7777-4777-8777-777777777777','vehicle_id','55555555-5555-4555-8555-555555555555','starts_at',now()+interval '5 minutes','ends_at',now()+interval '65 minutes'),gen_random_uuid()) quote;
alter table dp_fixture add column booking jsonb;
update dp_fixture set booking=public.pnc_mutate('request_booking',jsonb_build_object('quote_id',quote->>'id'),gen_random_uuid());

select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
update dp_fixture set booking=public.pnc_mutate('approve_booking',jsonb_build_object('id',booking->>'id'),gen_random_uuid());

select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
update dp_fixture set booking=public.pnc_mutate('check_in',jsonb_build_object('id',booking->>'id'),gen_random_uuid());

select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
update dp_fixture set booking=public.pnc_mutate('start_service',jsonb_build_object('id',booking->>'id'),gen_random_uuid());
update dp_fixture set booking=public.pnc_mutate('end_service',jsonb_build_object('id',booking->>'id'),gen_random_uuid());

select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
update dp_fixture set booking=public.pnc_mutate('confirm_completion',jsonb_build_object('id',booking->>'id'),gen_random_uuid());

select extensions.is(private.peak_occupancy('66666666-6666-4666-8666-666666666666',now()+interval '66 minutes',now()+interval '75 minutes'),1,'Completed booking preserves 15-minute turnaround buffer');

-- 2. Account closure is blocked until the participant answers pending direct payment confirmation.
select extensions.throws_ok(
 $q$select public.pnc_mutate('request_closure','{}',gen_random_uuid())$q$,
 'P0001','PENDING_PAYMENT_CONFIRMATION: Submit your direct payment confirmation on completed bookings before closing your account.',
 'Consumer cannot close account while direct payment confirmation is unanswered'
);

-- 3. Separate consumer and provider direct payment confirmations, disagreement, mutual confirmation, and idempotency.
select extensions.is(
 (select public.pnc_mutate('confirm_direct_payment',jsonb_build_object('booking_id',booking->>'id','confirmed',true,'note','Paid cash at gate'),'91919191-9191-4919-8919-919191919191')->>'confirmation_status' from dp_fixture),
 'consumer_reported_paid','Consumer Yes sets status to consumer_reported_paid'
);
select extensions.is(
 (select public.pnc_mutate('confirm_direct_payment',jsonb_build_object('booking_id',booking->>'id','confirmed',true,'note','Paid cash at gate'),'91919191-9191-4919-8919-919191919191')->>'confirmation_status' from dp_fixture),
 'consumer_reported_paid','Idempotent replay returns original direct payment response'
);

select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
select extensions.is(
 (select public.pnc_mutate('confirm_direct_payment',jsonb_build_object('booking_id',booking->>'id','confirmed',false,'note','Not received yet'),gen_random_uuid())->>'confirmation_status' from dp_fixture),
 'disagreement','Consumer Yes + Provider No produces disagreement'
);
select extensions.is((select status from private.obligations where booking_id=(select (booking->>'id')::uuid from dp_fixture)),'due','Disagreement keeps obligation status due');

select extensions.is(
 (select public.pnc_mutate('confirm_direct_payment',jsonb_build_object('booking_id',booking->>'id','confirmed',true,'note','Received now'),gen_random_uuid())->>'confirmation_status' from dp_fixture),
 'confirmed_by_both','Provider Yes completes mutual confirmation'
);
select extensions.is((select status from private.obligations where booking_id=(select (booking->>'id')::uuid from dp_fixture)),'paid','Mutual confirmation marks obligation paid');

-- 4. Historical gateway-settled obligations cannot be reopened via confirm_direct_payment.
update private.obligations set payment_mode='gateway' where booking_id=(select (booking->>'id')::uuid from dp_fixture);
select extensions.throws_ok(
 $q$select public.pnc_mutate('confirm_direct_payment',jsonb_build_object('booking_id',(select booking->>'id' from dp_fixture),'confirmed',false),gen_random_uuid())$q$,
 'P0001','HISTORICAL_GATEWAY_PAYMENT: Historical gateway-settled obligations are read-only and cannot be changed through direct payment confirmation.',
 'Historical gateway payment is immutable under confirm_direct_payment'
);

-- 5. Pre-upgrade suspended provider with null previous_status reinstates to approved via revision fallback (#01).
update private.provider_applications set status='suspended',previous_status=null where user_id='22222222-2222-4222-8222-222222222222';
insert into private.restrictions(id,user_id,reason,explanation,created_by)
values('92929292-9292-4929-8929-929292929292','22222222-2222-4222-8222-222222222222','provider_suspension','Legacy suspension before upgrade.','33333333-3333-4333-8333-333333333333');
select set_config('request.jwt.claims','{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","session_id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","aal":"aal2"}',true);
select public.pnc_mutate('clear_suspension','{"id":"92929292-9292-4929-8929-929292929292","reason":"Verified and reinstated after audit."}',gen_random_uuid());
select extensions.is((select status from private.provider_applications where user_id='22222222-2222-4222-8222-222222222222'),'approved','Pre-upgrade suspended provider reinstates to approved instead of draft');

-- 6. Upload abort tombstone prevents a late record_file commit (#57).
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select extensions.is((public.pnc_system('abort_file_upload','{"file_id":"93939393-9393-4939-8939-939393939393"}')->>'should_delete')::boolean,true,'Aborting unrecorded upload permits compensating Storage delete');
select extensions.throws_ok(
 $q$select public.pnc_system('record_file','{"file_id":"93939393-9393-4939-8939-939393939393","owner_id":"11111111-1111-4111-8111-111111111111","entity_type":"case","entity_id":"11111111-1111-4111-8111-111111111111","category":"supporting","path":"11111111-1111-4111-8111-111111111111/93939393-9393-4939-8939-939393939393","mime_type":"image/png","size_bytes":100,"sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","scan_status":"clean"}')$q$,
 'P0001','UPLOAD_ABORTED: This upload was aborted during reconciliation and must be retried.',
 'Aborted upload cannot later commit in record_file'
);

-- 7. Data access request completion records verifiable SHA-256 export disposition (#43).
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
create temporary table dr_fixture as select public.pnc_mutate('request_data','{}',gen_random_uuid()) req;
select set_config('request.jwt.claims','{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","session_id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","aal":"aal2"}',true);
select extensions.ok(
 (select length(public.pnc_mutate('data_request_decision',jsonb_build_object('id',req->>'id','status','completed','reason','Export verified and delivered to user.'),gen_random_uuid())->'disposition'->>'export_sha256')=64 from dr_fixture),
 'Completing an access request records a 64-char SHA-256 export digest'
);

select * from extensions.finish();
rollback;
