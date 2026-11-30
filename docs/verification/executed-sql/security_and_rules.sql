-- Runs only against an isolated Supabase test database through `supabase test db`.
begin;
set local search_path=public,extensions;
create temporary table pnc_test_tap(line text);
create extension if not exists pgtap with schema extensions;
select extensions.plan(22);

insert into pnc_test_tap select extensions.ok(not has_function_privilege('anon','public.pnc_read(text,jsonb)','execute'),'Anonymous clients cannot read the protected app API');
insert into pnc_test_tap select extensions.ok(not has_function_privilege('anon','public.pnc_mutate(text,jsonb,uuid)','execute'),'Anonymous clients cannot mutate app records');
insert into pnc_test_tap select extensions.ok(not has_function_privilege('authenticated','public.pnc_system(text,jsonb)','execute'),'Clients cannot invoke server financial operations');
insert into pnc_test_tap select extensions.ok(has_function_privilege('service_role','public.pnc_system(text,jsonb)','execute'),'Server role can invoke the system API');
insert into pnc_test_tap select extensions.ok(not exists(select 1 from information_schema.role_table_grants where grantee in ('anon','authenticated') and table_schema='private'),'Private tables have no client table grants');
insert into pnc_test_tap select extensions.ok(not exists(select 1 from pg_class t join pg_namespace n on n.oid=t.relnamespace where n.nspname='private' and t.relkind='r' and not t.relrowsecurity),'Every private table has RLS enabled');
insert into pnc_test_tap select extensions.ok((select not public from storage.buckets where id='pnc-private'),'Evidence bucket is private');
insert into pnc_test_tap select extensions.ok(not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and ('authenticated'=any(roles) or 'public'=any(roles)) and coalesce(qual,'') ilike '%pnc-private%'),'No direct client evidence download policy');
insert into pnc_test_tap select extensions.ok(private.valid_opening('[{"weekday":1,"start_minute":0,"end_minute":1440}]'),'Full-day opening interval is valid');
insert into pnc_test_tap select extensions.ok(not private.valid_opening('[{"weekday":7,"start_minute":0,"end_minute":1440}]'),'Invalid weekday is rejected');
insert into pnc_test_tap select extensions.ok(not private.valid_opening('[{"weekday":1,"start_minute":600,"end_minute":300}]'),'Reversed opening interval is rejected');
insert into pnc_test_tap select extensions.ok(not private.valid_opening('[{"weekday":1}]'),'Missing schedule fields are rejected');
insert into pnc_test_tap select extensions.ok(not private.valid_opening('[{"weekday":1,"start_minute":null,"end_minute":1440}]'),'Null schedule fields are rejected');
insert into pnc_test_tap select extensions.ok(private.message_blocked('０３００１２３４５６７'),'Full-width phone is blocked');
insert into pnc_test_tap select extensions.ok(private.message_blocked('٠٣٠٠١٢٣٤٥٦٧'),'Arabic-Indic phone is blocked');
insert into pnc_test_tap select extensions.ok(private.message_blocked('۰۳۰۰۱۲۳۴۵۶۷'),'Persian phone is blocked');
insert into pnc_test_tap select extensions.ok(private.message_blocked('ａｌｉ＠ｅｘａｍｐｌｅ．ｃｏｍ'),'Full-width email is blocked');
insert into pnc_test_tap select extensions.ok(private.message_blocked('ali at example dot com'),'Obfuscated email is blocked on the database');
insert into pnc_test_tap select extensions.ok(private.message_blocked('zero three zero zero one two three four five six seven'),'Spelled phone is blocked on the database');
insert into pnc_test_tap select extensions.ok(not private.message_blocked('Is the gate open?'),'Ordinary booking message is permitted');
insert into pnc_test_tap select extensions.ok(exists(select 1 from private.policy_versions where approved and fee_basis_points=500 and cancellation_fine_minor=20000 and reason like 'Provisional defaults authorised%'),'Owner-authorised initial 5 percent fee and PKR 200 fine are installed');
insert into pnc_test_tap select extensions.ok((select environment='sandbox' and not gateway_settlement_approved from private.runtime_config where id),'A new installation cannot claim live payment or approved settlements');
insert into pnc_test_tap select * from extensions.finish();
do $verify$ declare passed integer; failures text; begin
 select count(*) into passed from pnc_test_tap where line ~ '^ok [0-9]+';
 select string_agg(line,E'\n') into failures from pnc_test_tap where line ~ '^not ok' or line like '# Looks like%' or line like '# Failed%';
 if passed<>22 or failures is not null then raise exception 'DATABASE_TEST_FAILED: expected 22 passing assertions, got %. %',passed,coalesce(failures,''); end if;
end $verify$;
rollback;
select jsonb_build_object('suite','security_and_rules','passed',22,'failed',0,'fixtures_rolled_back',true) as verified_database_test;
