begin;
create extension if not exists pgtap with schema extensions;
select extensions.no_plan();

-- Test fixtures are transaction-local. These are not production seed accounts.
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_user_meta_data) values
('11111111-1111-4111-8111-111111111111','authenticated','authenticated','consumer@pnc-test.invalid',now(),'{"display_name":"Test Consumer","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}'),
('22222222-2222-4222-8222-222222222222','authenticated','authenticated','provider@pnc-test.invalid',now(),'{"display_name":"Test Provider","terms_accepted":true,"terms_version":"2026-12-02","privacy_version":"2026-12-02"}');
insert into auth.sessions(id,user_id,created_at,updated_at) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',now(),now()),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222',now(),now());
insert into private.provider_applications(user_id,legal_name,identity_number,permission_description,status) values('22222222-2222-4222-8222-222222222222','Test Provider','TEST-123','Test-only permission evidence.','approved');
insert into private.policy_versions(id,approved,fee_basis_points,cancellation_fine_minor,approved_by,reason) values('33333333-3333-4333-8333-333333333333',true,500,20000,'22222222-2222-4222-8222-222222222222','Explicit test policy; never a production default.');
insert into private.vehicles(id,user_id,label,category,electric) values('44444444-4444-4444-8444-444444444444','11111111-1111-4111-8111-111111111111','Test car','car',false);
insert into private.resources(id,owner_id,label,kind,capacity,opening) values('55555555-5555-4555-8555-555555555555','22222222-2222-4222-8222-222222222222','Test bay','parking',1,'[{"weekday":0,"start_minute":0,"end_minute":1440},{"weekday":1,"start_minute":0,"end_minute":1440},{"weekday":2,"start_minute":0,"end_minute":1440},{"weekday":3,"start_minute":0,"end_minute":1440},{"weekday":4,"start_minute":0,"end_minute":1440},{"weekday":5,"start_minute":0,"end_minute":1440},{"weekday":6,"start_minute":0,"end_minute":1440}]');
insert into private.listings(id,owner_id,active) values('66666666-6666-4666-8666-666666666666','22222222-2222-4222-8222-222222222222',true);
insert into private.listing_revisions(id,listing_id,version,title,description,service_type,address,location,vehicle_types,rate_minor,unit_minutes,status) values('77777777-7777-4777-8777-777777777777','66666666-6666-4666-8666-666666666666',1,'Test parking','Parking fixture for database tests only.','parking','Test address in Lahore',extensions.st_setsrid(extensions.st_makepoint(74.3587,31.5204),4326)::extensions.geography,array['car'],10000,60,'approved');
update private.listings set approved_revision_id='77777777-7777-4777-8777-777777777777' where id='66666666-6666-4666-8666-666666666666';
insert into private.listing_resources(revision_id,resource_id) values('77777777-7777-4777-8777-777777777777','55555555-5555-4555-8555-555555555555');

-- Aged records plus current relationships; nothing survives this transaction.
insert into private.quotes(id,consumer_id,listing_id,revision_id,vehicle_id,starts_at,ends_at,amount_minor,policy_id,snapshot,expires_at,consumed)
values('88888888-8888-4888-8888-888888888888','11111111-1111-4111-8111-111111111111','66666666-6666-4666-8666-666666666666','77777777-7777-4777-8777-777777777777','44444444-4444-4444-8444-444444444444',now()-interval '500 days',now()-interval '499 days',10000,'33333333-3333-4333-8333-333333333333','{}',now()-interval '500 days',true);
insert into private.bookings(id,quote_id,consumer_id,provider_id,listing_id,revision_id,vehicle_id,starts_at,ends_at,status,expires_at,hold_enabled,amount_minor,policy_id,snapshot)
values('99999999-9999-4999-8999-999999999999','88888888-8888-4888-8888-888888888888','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','66666666-6666-4666-8666-666666666666','77777777-7777-4777-8777-777777777777','44444444-4444-4444-8444-444444444444',now()-interval '500 days',now()-interval '499 days','completed',now()-interval '500 days',false,10000,'33333333-3333-4333-8333-333333333333','{}');
insert into private.conversations(id,consumer_id,provider_id,listing_id,booking_id) values
('aaaaaaaa-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','66666666-6666-4666-8666-666666666666','99999999-9999-4999-8999-999999999999'),
('aaaaaaaa-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','66666666-6666-4666-8666-666666666666',null);
insert into private.messages(id,conversation_id,sender_id,body,created_at) values
('bbbbbbbb-1111-4111-8111-111111111111','aaaaaaaa-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','Retained evidence message.',now()-interval '500 days'),
('bbbbbbbb-2222-4222-8222-222222222222','aaaaaaaa-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111','Ordinary expired message.',now()-interval '500 days');
insert into private.obligations(id,consumer_id,provider_id,booking_id,purpose,amount_minor,fee_basis_points,status)
values('cccccccc-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','99999999-9999-4999-8999-999999999999','service',10000,500,'paid');
insert into private.payment_attempts(id,obligation_id,consumer_id,provider,reference,amount_minor,environment,status)
values('dddddddd-1111-4111-8111-111111111111','cccccccc-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','jazzcash','T-RETENTION-FIXTURE',10000,'sandbox','paid');
insert into private.reviews(id,booking_id,consumer_id,provider_id,rating,body)
values('eeeeeeee-1111-4111-8111-111111111111','99999999-9999-4999-8999-999999999999','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222',4,'Fixture review.');
select extensions.ok(not has_function_privilege('authenticated','private.retention_held(text,uuid)','execute'),'Clients cannot invoke private retention controls');
select extensions.ok(not has_function_privilege('anon','private.retention_context(text,uuid)','execute'),'Anonymous users cannot inspect private evidence links');
select extensions.ok(not private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'Unreported expired chat has no case hold');
insert into private.cases(id,reporter_id,entity_type,entity_id,category,explanation)
values('ffffffff-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','message','bbbbbbbb-1111-4111-8111-111111111111','privacy','Retention fixture report.');
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A direct unresolved message report holds the evidence');
update private.cases set status='resolved',created_at=now()-interval '700 days',resolved_at=now() where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A recently resolved old report is retained from resolution');
update private.cases set resolved_at=now()-interval '400 days' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(not private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A resolved report releases its hold after the approved record period');
update private.cases set status='open',entity_type='payment',entity_id='bbbbbbbb-1111-4111-8111-111111111111' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(not private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'Equal UUIDs with different entity types do not create a false hold');
update private.cases set entity_type='booking',entity_id='99999999-9999-4999-8999-999999999999' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A linked booking dispute holds its aged chat');
select extensions.ok(not private.retention_held('message','bbbbbbbb-2222-4222-8222-222222222222'),'A separate pre-booking conversation is not held by another booking');
update private.cases set entity_type='completion' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A completion dispute holds booking chat');
update private.cases set entity_type='listing',entity_id='66666666-6666-4666-8666-666666666666' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A resource report holds its related chat');
update private.cases set entity_type='payment',entity_id='dddddddd-1111-4111-8111-111111111111' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A verified-payment report holds service chat');
update private.cases set entity_type='review',entity_id='eeeeeeee-1111-4111-8111-111111111111' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A linked review case holds service chat');
update private.cases set entity_type='account',entity_id='11111111-1111-4111-8111-111111111111' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A consumer-account case holds related personal evidence');
update private.cases set entity_id='22222222-2222-4222-8222-222222222222' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('message','bbbbbbbb-1111-4111-8111-111111111111'),'A provider-account case holds related personal evidence');
insert into private.files(id,owner_id,entity_type,entity_id,category,path,mime_type,size_bytes,sha256,scan_status,superseded_at) values
('12121212-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','listing','77777777-7777-4777-8777-777777777777','photo','22222222-2222-4222-8222-222222222222/12121212-1111-4111-8111-111111111111','image/png',100,repeat('a',64),'clean',now()-interval '100 days'),
('12121212-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111','case','ffffffff-1111-4111-8111-111111111111','supporting','11111111-1111-4111-8111-111111111111/12121212-2222-4222-8222-222222222222','image/png',100,repeat('a',64),'clean',now()-interval '100 days');
select extensions.ok(private.retention_held('file','12121212-2222-4222-8222-222222222222'),'Case-file holds use the case ID as well as its subject');
update private.cases set entity_type='listing',entity_id='66666666-6666-4666-8666-666666666666' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('file','12121212-1111-4111-8111-111111111111'),'Revision-attached listing evidence follows the listing report ID');
update private.cases set entity_type='booking',entity_id='99999999-9999-4999-8999-999999999999' where id='ffffffff-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('file','12121212-1111-4111-8111-111111111111'),'Resource photo evidence is held by related service disputes');
insert into private.files(id,owner_id,entity_type,entity_id,category,path,mime_type,size_bytes,sha256,scan_status,superseded_at)
select '12121212-3333-4333-8333-333333333333',user_id,'provider',id,'identity',user_id::text||'/12121212-3333-4333-8333-333333333333','application/pdf',100,repeat('a',64),'clean',now()-interval '100 days' from private.provider_applications where user_id='22222222-2222-4222-8222-222222222222';
select extensions.ok(private.retention_held('file','12121212-3333-4333-8333-333333333333'),'Provider identity evidence is held by the provider service dispute');
insert into private.restrictions(id,user_id,reason,explanation) values('13131313-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','suspension','Retention appeal fixture.');
insert into private.appeals(id,user_id,restriction_id,explanation,created_at) values('14141414-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','13131313-1111-4111-8111-111111111111','Test-only appeal explanation.',now()-interval '500 days');
insert into private.files(id,owner_id,entity_type,entity_id,category,path,mime_type,size_bytes,sha256,scan_status,superseded_at)
values('12121212-4444-4444-8444-444444444444','11111111-1111-4111-8111-111111111111','appeal','14141414-1111-4111-8111-111111111111','supporting','11111111-1111-4111-8111-111111111111/12121212-4444-4444-8444-444444444444','image/png',100,repeat('a',64),'clean',now()-interval '100 days');
select extensions.ok(private.retention_held('file','12121212-4444-4444-8444-444444444444'),'A pending appeal retains its evidence even when old');
update private.appeals set status='rejected',reviewed_at=now() where id='14141414-1111-4111-8111-111111111111';
select extensions.ok(private.retention_held('file','12121212-4444-4444-8444-444444444444'),'A recently reviewed appeal starts a fresh evidence period');
update private.appeals set reviewed_at=now()-interval '400 days' where id='14141414-1111-4111-8111-111111111111';
select extensions.ok(not private.retention_held('file','12121212-4444-4444-8444-444444444444'),'An expired decided appeal releases its evidence');
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select extensions.ok(not public.pnc_system('files_to_purge') @> '[{"id":"12121212-1111-4111-8111-111111111111"}]','The actual cleanup candidates exclude held resource photos');
select extensions.ok(public.pnc_system('files_to_purge') @> '[{"id":"12121212-4444-4444-8444-444444444444"}]','The actual cleanup candidates include expired unheld appeal evidence');
update private.files set superseded_at=now()-interval '1 day' where id='12121212-4444-4444-8444-444444444444';
select extensions.ok(not public.pnc_system('files_to_purge') @> '[{"id":"12121212-4444-4444-8444-444444444444"}]','The verification retention deadline is enforced');
select public.pnc_system('housekeeping');
select extensions.ok(exists(select 1 from private.messages where id='bbbbbbbb-1111-4111-8111-111111111111'),'Actual housekeeping preserves held old chat');
select extensions.ok(not exists(select 1 from private.messages where id='bbbbbbbb-2222-4222-8222-222222222222'),'Actual housekeeping expires eligible ordinary chat');
select extensions.ok(exists(select 1 from pg_indexes where schemaname='private' and indexname='cases_retention_entity_idx'),'Retention case lookups have a compound index');
select extensions.ok(exists(select 1 from pg_indexes where schemaname='private' and indexname='files_retention_due_idx'),'Due verification evidence has a partial index');
select * from extensions.finish();
rollback;
