-- Runs against an isolated Supabase test database through `supabase test db`.
-- Proves server-side enforcement of temporary booking chat access and
-- authorized moderation access to retained chat evidence.
begin;
create extension if not exists pgtap with schema extensions;
select extensions.plan(18);

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_user_meta_data) values
('11111111-1111-4111-8111-111111111111','authenticated','authenticated','consumer@pnc-test.invalid',now(),'{"display_name":"Test Consumer","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}'),
('22222222-2222-4222-8222-222222222222','authenticated','authenticated','provider@pnc-test.invalid',now(),'{"display_name":"Test Provider","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}'),
('33333333-3333-4333-8333-333333333333','authenticated','authenticated','admin@pnc-test.invalid',now(),'{"display_name":"Test Admin","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}');
insert into auth.sessions(id,user_id,created_at,updated_at) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',now(),now()),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222',now(),now()),
('cccccccc-cccc-4ccc-8ccc-cccccccccccc','33333333-3333-4333-8333-333333333333',now(),now());
insert into private.admin_roles(user_id) values('33333333-3333-4333-8333-333333333333');
insert into private.provider_applications(user_id,legal_name,identity_number,permission_description,status)
values('22222222-2222-4222-8222-222222222222','Test Provider','TEST-123','Test-only permission evidence.','approved');
insert into private.policy_versions(id,approved,fee_basis_points,cancellation_fine_minor,approved_by,reason)
values('44444444-4444-4444-8444-444444444444',true,500,20000,'33333333-3333-4333-8333-333333333333','Test policy.');
insert into private.vehicles(id,user_id,label,category,electric)
values('55555555-5555-4555-8555-555555555555','11111111-1111-4111-8111-111111111111','Test car','car',false);
insert into private.resources(id,owner_id,label,kind,capacity,opening)
values('66666666-6666-4666-8666-666666666666','22222222-2222-4222-8222-222222222222','Test bay','parking',1,
 '[{"weekday":0,"start_minute":0,"end_minute":1440},{"weekday":1,"start_minute":0,"end_minute":1440},{"weekday":2,"start_minute":0,"end_minute":1440},{"weekday":3,"start_minute":0,"end_minute":1440},{"weekday":4,"start_minute":0,"end_minute":1440},{"weekday":5,"start_minute":0,"end_minute":1440},{"weekday":6,"start_minute":0,"end_minute":1440}]');
insert into private.listings(id,owner_id,active) values('77777777-7777-4777-8777-777777777777','22222222-2222-4222-8222-222222222222',true);
insert into private.listing_revisions(id,listing_id,version,title,description,service_type,address,location,vehicle_types,rate_minor,unit_minutes,status)
values('88888888-8888-4888-8888-888888888888','77777777-7777-4777-8777-777777777777',1,'Test bay','Parking fixture for temporary chat tests.','parking','Gulberg III, Lahore',
 extensions.st_setsrid(extensions.st_makepoint(74.3587,31.5204),4326)::extensions.geography,array['car'],10000,60,'approved');
update private.listings set approved_revision_id='88888888-8888-4888-8888-888888888888' where id='77777777-7777-4777-8777-777777777777';
insert into private.listing_resources(revision_id,resource_id) values('88888888-8888-4888-8888-888888888888','66666666-6666-4666-8666-666666666666');

-- Consumer quotes and requests a booking (starts pending).
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
create temporary table chat_fixture as
select public.pnc_mutate('quote',jsonb_build_object('listing_id','77777777-7777-4777-8777-777777777777','vehicle_id','55555555-5555-4555-8555-555555555555','starts_at',now()+interval '10 minutes','ends_at',now()+interval '70 minutes'),gen_random_uuid()) quote;
alter table chat_fixture add column booking jsonb;
alter table chat_fixture add column thread jsonb;
alter table chat_fixture add column report jsonb;
update chat_fixture set booking=public.pnc_mutate('request_booking',jsonb_build_object('quote_id',quote->>'id'),gen_random_uuid());

select extensions.is((select (booking->>'chat_open')::boolean from chat_fixture),false,'Pending booking reports chat_open=false');
select extensions.throws_ok(
 $q$select public.pnc_mutate('conversation',jsonb_build_object('booking_id',(select booking->>'id' from chat_fixture)),gen_random_uuid())$q$,
 '42501','CHAT_NOT_ACTIVE: Booking chat opens after provider approval.','Pending booking cannot open temporary chat'
);

-- Provider approves booking -> temporary chat opens for both participants.
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
update chat_fixture set booking=public.pnc_mutate('approve_booking',jsonb_build_object('id',booking->>'id'),gen_random_uuid());
select extensions.is((select (booking->>'chat_open')::boolean from chat_fixture),true,'Confirmed booking reports chat_open=true');
update chat_fixture set thread=public.pnc_mutate('conversation',jsonb_build_object('booking_id',booking->>'id'),gen_random_uuid());
select extensions.ok((select thread->>'id' is not null from chat_fixture),'Provider can open confirmed booking chat');
select extensions.is((select public.pnc_mutate('send_message',jsonb_build_object('conversation_id',thread->>'id','body','Gate 2 is open for you.'),gen_random_uuid())->>'delivery_state' from chat_fixture),'sent','Provider can send message while confirmed');

select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
select extensions.is((select jsonb_array_length(public.pnc_read('messages',jsonb_build_object('id',thread->>'id'))) from chat_fixture),1,'Consumer can read messages while confirmed');
select extensions.is((select public.pnc_mutate('send_message',jsonb_build_object('conversation_id',thread->>'id','body','Arriving in five minutes.'),gen_random_uuid())->>'delivery_state' from chat_fixture),'sent','Consumer can send message while confirmed');

-- Complete the booking lifecycle: check_in -> start_service -> end_service -> confirm_completion.
update chat_fixture set booking=public.pnc_mutate('check_in',jsonb_build_object('id',booking->>'id'),gen_random_uuid());
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
update chat_fixture set booking=public.pnc_mutate('start_service',jsonb_build_object('id',booking->>'id'),gen_random_uuid());
update chat_fixture set booking=public.pnc_mutate('end_service',jsonb_build_object('id',booking->>'id'),gen_random_uuid());
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
update chat_fixture set booking=public.pnc_mutate('confirm_completion',jsonb_build_object('id',booking->>'id'),gen_random_uuid());

select extensions.is((select (booking->>'chat_open')::boolean from chat_fixture),false,'Completed booking reports chat_open=false');
select extensions.is(jsonb_array_length(public.pnc_read('conversations')),0,'Completed booking chat disappears from consumer conversation list');
select extensions.throws_ok(
 $q$select public.pnc_read('messages',jsonb_build_object('id',(select thread->>'id' from chat_fixture)))$q$,
 '42501','CHAT_CLOSED: This booking chat is no longer accessible. Report an issue from booking history if needed.','Consumer loses read access after completion'
);
select extensions.throws_ok(
 $q$select public.pnc_mutate('send_message',jsonb_build_object('conversation_id',(select thread->>'id' from chat_fixture),'body','After close.'),gen_random_uuid())$q$,
 '42501','CHAT_CLOSED: This booking chat is closed. Report an issue from booking history if needed.','Consumer loses send access after completion'
);
select extensions.is(jsonb_array_length(public.pnc_read('my_data')->'messages'),0,'Closed booking chat is excluded from participant my_data export');

-- Provider also loses read and send access after completion.
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
select extensions.is(jsonb_array_length(public.pnc_read('conversations')),0,'Completed booking chat disappears from provider conversation list');
select extensions.throws_ok(
 $q$select public.pnc_read('messages',jsonb_build_object('id',(select thread->>'id' from chat_fixture)))$q$,
 '42501','CHAT_CLOSED: This booking chat is no longer accessible. Report an issue from booking history if needed.','Provider loses read access after completion'
);
select extensions.throws_ok(
 $q$select public.pnc_mutate('send_message',jsonb_build_object('conversation_id',(select thread->>'id' from chat_fixture),'body','Provider after close.'),gen_random_uuid())$q$,
 '42501','CHAT_CLOSED: This booking chat is closed. Report an issue from booking history if needed.','Provider loses send access after completion'
);

-- Consumer can still report an issue from booking history, and authorized admin can inspect retained chat evidence.
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
update chat_fixture set report=public.pnc_mutate('report',jsonb_build_object('entity_type','booking','entity_id',booking->>'id','category','Access issue','explanation','Gate instructions in chat did not match arrival.'),gen_random_uuid());
select extensions.ok((select report->>'id' is not null from chat_fixture),'Consumer can report an issue after booking closes');
select extensions.ok(private.retention_held('booking',(select (booking->>'id')::uuid from chat_fixture)),'Post-booking report holds retained booking and chat evidence');

select set_config('request.jwt.claims','{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","session_id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","aal":"aal2"}',true);
select extensions.is(
 (select jsonb_array_length(public.pnc_read('admin_case',jsonb_build_object('id',report->>'id','purpose','Investigate post-booking report')) -> 'chat_evidence') from chat_fixture),
 2,'Authorised administrator can inspect retained chat evidence through reported case'
);

select * from extensions.finish();
rollback;
