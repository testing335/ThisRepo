-- Isolated PostgreSQL regression for the owner's editable default charges.
begin;
set local search_path=public,extensions;
create temporary table pnc_test_tap(line text);
create extension if not exists pgtap with schema extensions;
select extensions.plan(16);
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_user_meta_data) values
('11111111-1111-4111-8111-111111111111','authenticated','authenticated','consumer@pnc-test.invalid',now(),'{"display_name":"Test Consumer","terms_accepted":true,"terms_version":"2026-10-06"}'),
('22222222-2222-4222-8222-222222222222','authenticated','authenticated','provider@pnc-test.invalid',now(),'{"display_name":"Test Provider","terms_accepted":true,"terms_version":"2026-10-06"}');
insert into auth.sessions(id,user_id,created_at,updated_at) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',now(),now()),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222',now(),now());
insert into private.provider_applications(user_id,legal_name,identity_number,permission_description,status) values('22222222-2222-4222-8222-222222222222','Test Provider','TEST-123','Test-only permission evidence.','approved');
insert into private.vehicles(id,user_id,label,category,electric) values('44444444-4444-4444-8444-444444444444','11111111-1111-4111-8111-111111111111','Test car','car',false);
insert into private.resources(id,owner_id,label,kind,capacity,opening) values('55555555-5555-4555-8555-555555555555','22222222-2222-4222-8222-222222222222','Test bay','parking',1,'[{"weekday":0,"start_minute":0,"end_minute":1440},{"weekday":1,"start_minute":0,"end_minute":1440},{"weekday":2,"start_minute":0,"end_minute":1440},{"weekday":3,"start_minute":0,"end_minute":1440},{"weekday":4,"start_minute":0,"end_minute":1440},{"weekday":5,"start_minute":0,"end_minute":1440},{"weekday":6,"start_minute":0,"end_minute":1440}]');
insert into private.listings(id,owner_id,active) values('66666666-6666-4666-8666-666666666666','22222222-2222-4222-8222-222222222222',true);
insert into private.listing_revisions(id,listing_id,version,title,description,service_type,address,location,vehicle_types,rate_minor,unit_minutes,status) values('77777777-7777-4777-8777-777777777777','66666666-6666-4666-8666-666666666666',1,'Test parking','Parking fixture for database tests only.','parking','Test address in Lahore',extensions.st_setsrid(extensions.st_makepoint(74.3587,31.5204),4326)::extensions.geography,array['car'],10000,60,'approved');
update private.listings set approved_revision_id='77777777-7777-4777-8777-777777777777';
insert into private.listing_resources(revision_id,resource_id) values('77777777-7777-4777-8777-777777777777','55555555-5555-4555-8555-555555555555');

insert into pnc_test_tap select extensions.is((private.current_policy()).fee_basis_points,500,'Initial provider fee is 5 percent');
insert into pnc_test_tap select extensions.is((private.current_policy()).cancellation_fine_minor,20000::bigint,'Initial fine is PKR 200');
insert into pnc_test_tap select extensions.ok((private.current_policy()).reason like 'Provisional defaults authorised%','Initial charges retain their owner-authorisation provenance');
insert into pnc_test_tap select extensions.throws_ok($q$update private.policy_versions set fee_basis_points=999 where reason like 'Provisional defaults authorised%'$q$,'P0001','IMMUTABLE_RECORD: Historical records cannot be rewritten.','An approved policy cannot be edited in place');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
create temporary table original_quote as select public.pnc_mutate('quote',jsonb_build_object('listing_id','66666666-6666-4666-8666-666666666666','vehicle_id','44444444-4444-4444-8444-444444444444','starts_at',now()+interval '1 day','ends_at',now()+interval '1 day 1 hour'),gen_random_uuid()) value;
insert into pnc_test_tap select extensions.is((select (value->>'amount_minor')::bigint from original_quote),10000::bigint,'Consumer quote uses the reviewed listing price');
insert into pnc_test_tap select extensions.is((select p.fee_basis_points from original_quote q join private.policy_versions p on p.id=(q.value->>'policy_id')::uuid),500,'The original quote accepts its initial fee-policy version');
insert into private.admin_roles(user_id) values('22222222-2222-4222-8222-222222222222');
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal1"}',true);
insert into pnc_test_tap select extensions.throws_ok($q$select public.pnc_mutate('save_policy','{"fee_basis_points":750,"cancellation_fine_minor":30000,"accept_policy":true,"reason":"Owner adjusts provisional charges for this test."}',gen_random_uuid())$q$,'42501','MFA_REQUIRED: Verify your administrator authenticator code.','Changing fees requires the administrator second factor');
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","session_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","aal":"aal2"}',true);
create temporary table changed_policy as select public.pnc_mutate('save_policy','{"fee_basis_points":750,"cancellation_fine_minor":30000,"accept_policy":true,"reason":"Owner adjusts provisional charges for this test."}','98989898-9898-4989-8989-989898989898') value;
insert into pnc_test_tap select extensions.is((select (value->>'fee_basis_points')::integer from changed_policy),750,'A new approved version can change the fee to 7.5 percent');
insert into pnc_test_tap select extensions.is((select (value->>'cancellation_fine_minor')::bigint from changed_policy),30000::bigint,'A new approved version can change the fine to PKR 300');
insert into pnc_test_tap select extensions.is(public.pnc_mutate('save_policy','{"fee_basis_points":750,"cancellation_fine_minor":30000,"accept_policy":true,"reason":"Owner adjusts provisional charges for this test."}','98989898-9898-4989-8989-989898989898')->>'id',(select value->>'id' from changed_policy),'Retry returns one policy revision rather than creating another');
insert into pnc_test_tap select extensions.is((private.current_policy()).fee_basis_points,750,'New quotes use the changed policy');
insert into pnc_test_tap select extensions.is((select p.fee_basis_points from original_quote q join private.policy_versions p on p.id=(q.value->>'policy_id')::uuid),500,'Changing policy preserves the already accepted quote');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","session_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","aal":"aal1"}',true);
create temporary table original_booking as select public.pnc_mutate('request_booking',jsonb_build_object('quote_id',value->>'id'),gen_random_uuid()) value from original_quote;
insert into pnc_test_tap select extensions.is((select value->>'policy_id' from original_booking),(select value->>'policy_id' from original_quote),'A booking from an accepted quote keeps its original policy');
insert into pnc_test_tap select extensions.is((select (value->>'amount_minor')::bigint from original_booking),10000::bigint,'A fee-policy change does not surcharge the accepted consumer amount');
create temporary table new_quote as select public.pnc_mutate('quote',jsonb_build_object('listing_id','66666666-6666-4666-8666-666666666666','vehicle_id','44444444-4444-4444-8444-444444444444','starts_at',now()+interval '2 days','ends_at',now()+interval '2 days 1 hour'),gen_random_uuid()) value;
insert into pnc_test_tap select extensions.is((select p.fee_basis_points from new_quote q join private.policy_versions p on p.id=(q.value->>'policy_id')::uuid),750,'Later quotes accept the updated fee');
insert into pnc_test_tap select extensions.is((select (value->>'amount_minor')::bigint from new_quote),10000::bigint,'The provider fee remains an earnings deduction, not an extra consumer charge');
insert into pnc_test_tap select * from extensions.finish();
do $verify$ declare passed integer; failures text; begin select count(*) into passed from pnc_test_tap where line ~ '^ok [0-9]+'; select string_agg(line,E'\n') into failures from pnc_test_tap where line ~ '^not ok' or line like '# Looks like%' or line like '# Failed%'; if passed<>16 or failures is not null then raise exception 'DATABASE_TEST_FAILED: expected 16 assertions, got %. %',passed,coalesce(failures,''); end if; end $verify$; rollback; select jsonb_build_object('suite','default_charges_versioning','passed',16,'failed',0,'fixtures_rolled_back',true) as verified_database_test;
