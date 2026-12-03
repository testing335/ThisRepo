-- Committed deterministic forward migration for audit remediation & direct payments (#01-#66) + Admin Console RPCs.
begin;

-- 1. Reconcile profiles columns (#09)
alter table private.profiles add column if not exists first_name text check(first_name is null or length(first_name) between 1 and 40);
alter table private.profiles add column if not exists last_name text check(last_name is null or length(last_name) between 1 and 40);
alter table private.profiles add column if not exists cnic text check(cnic is null or length(cnic) between 5 and 25);
alter table private.profiles add column if not exists gender text check(gender is null or gender in ('male','female','other','prefer_not_to_say'));

-- 2. Provider previous_status for safe suspension/reinstatement (#01) + backfill pre-upgrade suspended providers
alter table private.provider_applications add column if not exists previous_status text check(previous_status is null or previous_status in ('draft','pending','approved','changes_requested','rejected'));
update private.provider_applications pa
set previous_status = coalesce(
 (select r.status from private.provider_application_revisions r where r.application_id = pa.id and r.status <> 'suspended' order by r.revision desc limit 1),
 case when exists(select 1 from private.audit au where au.entity_type = 'provider' and au.entity_id = pa.id and au.action = 'provider.approved')
       and not exists(select 1 from private.audit au where au.entity_type = 'provider' and au.entity_id = pa.id and au.action in ('provider.rejected','provider.changes_requested')
        and au.created_at > coalesce((select max(au2.created_at) from private.audit au2 where au2.entity_type = 'provider' and au2.entity_id = pa.id and au2.action = 'provider.approved'), '-infinity'::timestamptz))
      then 'approved' else 'draft' end
)
where pa.status = 'suspended' and pa.previous_status is null;

-- 3. Listing owner pause intent (#15) + backfill pre-upgrade paused approved listings
alter table private.listings add column if not exists paused_by_owner boolean not null default false;
update private.listings
set paused_by_owner = true
where approved_revision_id is not null and not active and not archived;

-- 4. Direct-payment dual participant confirmation + separate admin resolution columns on obligations (#65)
alter table private.obligations add column if not exists payment_mode text not null default 'direct' check(payment_mode in ('direct','gateway'));
alter table private.obligations add column if not exists consumer_confirmed boolean;
alter table private.obligations add column if not exists consumer_confirmed_at timestamptz;
alter table private.obligations add column if not exists consumer_confirmed_by uuid references private.profiles(id);
alter table private.obligations add column if not exists consumer_payment_note text check(consumer_payment_note is null or length(consumer_payment_note)<=200);
alter table private.obligations add column if not exists provider_confirmed boolean;
alter table private.obligations add column if not exists provider_confirmed_at timestamptz;
alter table private.obligations add column if not exists provider_confirmed_by uuid references private.profiles(id);
alter table private.obligations add column if not exists provider_payment_note text check(provider_payment_note is null or length(provider_payment_note)<=200);
alter table private.obligations add column if not exists admin_resolution text check(admin_resolution is null or admin_resolution in ('paid_verified','unpaid'));
alter table private.obligations add column if not exists admin_resolution_reason text check(admin_resolution_reason is null or length(admin_resolution_reason)<=2000);
alter table private.obligations add column if not exists admin_resolved_by uuid references private.profiles(id);
alter table private.obligations add column if not exists admin_resolved_at timestamptz;
update private.obligations o
set payment_mode = 'gateway'
where o.payment_mode = 'direct'
  and o.consumer_confirmed is null
  and o.provider_confirmed is null
  and (
   o.purpose = 'fine'
   or o.status in ('paid','reversed','waived')
   or exists(select 1 from private.payment_attempts pa where pa.obligation_id = o.id)
   or exists(select 1 from private.earnings e where e.obligation_id = o.id)
  );

-- 5. Support conversation reports in private.cases (#34)
alter table private.cases drop constraint if exists cases_entity_type_check;
alter table private.cases add constraint cases_entity_type_check check(entity_type in ('listing','booking','review','message','conversation','payment','completion','account'));

-- 6. Atomic purge claim, physical storage cleanup, and upload abort tombstones (#42, #57)
alter table private.files add column if not exists purge_claimed_at timestamptz;
alter table private.files add column if not exists storage_removed_at timestamptz;
update private.files set storage_removed_at = removed_at where removed_at is not null and storage_removed_at is null;
create table if not exists private.aborted_uploads (file_id uuid primary key, aborted_at timestamptz not null default now());
alter table private.aborted_uploads enable row level security;
revoke all on private.aborted_uploads from anon, authenticated, public;

-- 7. Data request verifiable fulfillment disposition (#43)
alter table private.data_requests add column if not exists disposition jsonb;

-- 8. Per-device push delivery tracking & skipped state on push_outbox (#46)
alter table private.push_outbox add column if not exists delivered_tokens text[] not null default '{}';
alter table private.push_outbox drop constraint if exists push_outbox_state_check;
alter table private.push_outbox add constraint push_outbox_state_check check(state in ('pending','leased','delivered','skipped','failed'));

-- 9. Policy version defaults for independent terms & privacy versions (#04)
alter table private.policy_versions alter column terms_version set default '2026-12-02';
alter table private.policy_versions alter column privacy_version set default '2026-12-02';

-- 10. Updated functions

create or replace function private.auth_profile_created() returns trigger language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare expected_terms text; expected_privacy text; submitted_terms text; submitted_privacy text;
begin
 select terms_version, privacy_version into expected_terms, expected_privacy
  from private.policy_versions where approved and effective_at<=now() order by effective_at desc, revision desc limit 1;
 expected_terms := coalesce(expected_terms, '2026-12-02');
 expected_privacy := coalesce(expected_privacy, '2026-12-02');
 submitted_terms := nullif(trim(coalesce(new.raw_user_meta_data->>'terms_version', '')), '');
 submitted_privacy := nullif(trim(coalesce(new.raw_user_meta_data->>'privacy_version', '')), '');
 if new.raw_user_meta_data->>'terms_accepted' is distinct from 'true'
    or submitted_terms is distinct from expected_terms
    or submitted_privacy is distinct from expected_privacy then
  raise exception 'TERMS_REQUIRED: Accept the current terms (%) and privacy notice (%).', expected_terms, expected_privacy;
 end if;
 insert into private.profiles(id,display_name,first_name,last_name,phone,cnic,gender,terms_version,privacy_version)
 values(
  new.id,
  left(coalesce(nullif(trim(new.raw_user_meta_data->>'display_name'),''),nullif(trim(concat_ws(' ',new.raw_user_meta_data->>'first_name',new.raw_user_meta_data->>'last_name')),''),'Consumer'),80),
  left(nullif(trim(new.raw_user_meta_data->>'first_name'),''),40),
  left(nullif(trim(new.raw_user_meta_data->>'last_name'),''),40),
  left(nullif(trim(new.raw_user_meta_data->>'phone'),''),30),
  left(nullif(trim(new.raw_user_meta_data->>'cnic'),''),25),
  case when new.raw_user_meta_data->>'gender' in ('male','female','other','prefer_not_to_say') then new.raw_user_meta_data->>'gender' else null end,
  submitted_terms, submitted_privacy
 );
 insert into private.audit(actor_id,action,entity_type,entity_id,detail) values(new.id,'account.register','account',new.id,jsonb_build_object('terms_version',submitted_terms,'privacy_version',submitted_privacy));
 return new;
end $$;

create or replace function private.peak_occupancy(resource uuid, starts timestamptz, finishes timestamptz, excluded uuid default null)
returns integer language sql stable set search_path='' as $$
 with relevant as (
  select c.* from private.claims c join private.bookings b on b.id=c.booking_id
  where c.resource_id=resource and c.starts_at<finishes and c.ends_at>starts and (excluded is null or b.id<>excluded)
   and (b.status in ('confirmed','checked_in','in_progress','completion_pending','completed') or (b.status='pending' and b.hold_enabled and b.expires_at>now()))
 ), events as (select greatest(starts_at,starts) t,quantity delta from relevant union all select least(ends_at,finishes),-quantity from relevant),
 totals as(select t,sum(delta) delta from events group by t), occupied as(select sum(delta) over(order by t) n from totals)
 select coalesce(max(n),0)::integer from occupied
$$;
create function private.valid_opening(opening jsonb) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare x jsonb;
begin
 if opening is null or jsonb_typeof(opening) is distinct from 'array' or jsonb_array_length(opening)>28 then return false; end if;
 for x in select value from jsonb_array_elements(opening) loop
  if jsonb_typeof(x) is distinct from 'object' or not(x ?& array['weekday','start_minute','end_minute']) or
     jsonb_typeof(x->'weekday') is distinct from 'number' or jsonb_typeof(x->'start_minute') is distinct from 'number' or jsonb_typeof(x->'end_minute') is distinct from 'number' or (x->>'weekday')::integer not between 0 and 6 or
     (x->>'start_minute')::integer not between 0 and 1439 or (x->>'end_minute')::integer not between 1 and 1440 or
     (x->>'start_minute')::integer >= (x->>'end_minute')::integer then return false; end if;
 end loop; return true;
exception when others then return false; end $$;

create or replace function private.validate_interval(l private.listings, revision private.listing_revisions, vehicle private.vehicles, starts timestamptz, finishes timestamptz, excluded uuid default null, policy_id uuid default null)
returns void language plpgsql stable set search_path='' as $$
#variable_conflict use_column
declare r record; p private.policy_versions;
begin
 if not private.listing_eligible(l) then raise exception 'LISTING_UNAVAILABLE: This listing is unavailable for new bookings.'; end if;
 if starts is null or finishes is null or starts<=now() or starts>=finishes or finishes-starts>interval '7 days' then
  raise exception 'INVALID_INTERVAL: Choose a future interval up to seven days.'; end if;
 if vehicle.id is null or vehicle.archived or not(vehicle.category=any(revision.vehicle_types)) then
  raise exception 'VEHICLE_INCOMPATIBLE: The vehicle does not fit this listing.'; end if;
 if revision.service_type<>'parking' and not vehicle.electric then raise exception 'VEHICLE_INCOMPATIBLE: Charging requires an electric vehicle.'; end if;
 if policy_id is null then p:=private.current_policy(); else select * into p from private.policy_versions where id=policy_id; end if;
 for r in select x.*,q.quantity from private.listing_resources q join private.resources x on x.id=q.resource_id where q.revision_id=revision.id loop
  if r.kind='charging' and r.connector is distinct from vehicle.connector then raise exception 'CONNECTOR_INCOMPATIBLE: Select a compatible connector.'; end if;
  if not private.resource_open(r.id,starts,finishes) then raise exception 'OUTSIDE_AVAILABILITY: The resource is closed or blocked during this interval.'; end if;
  if private.peak_occupancy(r.id,starts,finishes+(p.turnaround_minutes*interval '1 minute'),excluded)+r.quantity>r.capacity then
   raise exception 'SLOT_UNAVAILABLE: The requested resource capacity is already reserved.'; end if;
 end loop;
end $$;

create or replace function private.booking_chat_active(booking_status text) returns boolean language sql immutable set search_path='' as $$
 select booking_status in ('confirmed','checked_in','in_progress','completion_pending')
$$;
create function private.conversation_accessible(c private.conversations) returns boolean language sql stable set search_path='' as $$
 select case when c.booking_id is null then true else exists(select 1 from private.bookings b where b.id=c.booking_id and private.booking_chat_active(b.status)) end
$$;
create function private.direct_payment_status(consumer_paid boolean, provider_received boolean) returns text language sql immutable set search_path='' as $$
 select case
  when consumer_paid is true and provider_received is true then 'confirmed_by_both'
  when consumer_paid is false and provider_received is false then 'both_report_unpaid'
  when (consumer_paid is true and provider_received is false) or (consumer_paid is false and provider_received is true) then 'disagreement'
  when consumer_paid is true and provider_received is null then 'consumer_reported_paid'
  when consumer_paid is null and provider_received is true then 'provider_reported_received'
  when (consumer_paid is false and provider_received is null) or (consumer_paid is null and provider_received is false) then 'one_reports_unpaid'
  else 'awaiting_confirmations'
 end
$$;
create function private.booking_json(b private.bookings, viewer uuid) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(b)||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=b.consumer_id),
 'provider_name',(select display_name from private.profiles where id=b.provider_id),
 'chat_open',private.booking_chat_active(b.status),
 'dispute_open',exists(select 1 from private.cases cs where cs.entity_type='completion' and cs.entity_id=b.id and cs.status in ('open','investigating')),
 'obligation', (select (case when viewer=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end)||jsonb_build_object('confirmation_status',case when o.purpose='service' and o.payment_mode='direct' then private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed) else null end) from private.obligations o where o.booking_id=b.id),
 'review',(select to_jsonb(r) from private.reviews r where r.booking_id=b.id),
 'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at) from private.booking_events e where e.booking_id=b.id),'[]'::jsonb))
$$;
create function private.earning_json(e private.earnings) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(e)||jsonb_build_object('booking_id',o.booking_id,'payment_reference',a.reference,'payment_provider',a.provider,'payment_status',a.status,'currency',a.currency,'environment',a.environment,'verified_at',a.verified_at,'reversed_at',a.reversed_at)
 from private.obligations o join private.payment_attempts a on a.id=e.payment_attempt_id where o.id=e.obligation_id
$$;
create function private.message_blocked(body text) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare v text:=lower(normalize(body,NFKC)); stripped text;
begin
 v:=translate(v,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789');
 v:=regexp_replace(v,'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]','','g');
 v:=regexp_replace(v,'\m(at)\M','@','g'); v:=regexp_replace(v,'\m(dot)\M','.','g');
 v:=regexp_replace(v,'\mzero\M','0','g');v:=regexp_replace(v,'\mone\M','1','g');v:=regexp_replace(v,'\mtwo\M','2','g');v:=regexp_replace(v,'\mthree\M','3','g');v:=regexp_replace(v,'\mfour\M','4','g');v:=regexp_replace(v,'\mfive\M','5','g');v:=regexp_replace(v,'\msix\M','6','g');v:=regexp_replace(v,'\mseven\M','7','g');v:=regexp_replace(v,'\meight\M','8','g');v:=regexp_replace(v,'\mnine\M','9','g');
 -- Strip ordinary calendar dates (YYYY-MM-DD, DD/MM/YYYY) and clock times (HH:MM)
 -- before checking for contiguous phone-number digit sequences (#39).
 stripped:=regexp_replace(v,'\m[0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?\M',' ','g');
 return stripped ~ '(^|[^0-9a-z])(\+?92|0)[[:space:]().-]*3([[:space:]().-]*[0-9]){9}([^0-9]|$)'
  or stripped ~ '(^|[^0-9a-z])\+?([0-9][[:space:]().-]*){8,}([^0-9]|$)'
  or v~'[a-z0-9._%+-]+[[:space:]]*@[[:space:]]*[a-z0-9.-]+[[:space:]]*\.[[:space:]]*[a-z]{2,}'
  or v~'(https?://|www\.|wa\.me/|t\.me/|@[a-z0-9_]{3,})'
  or v~'(whatsapp|telegram|instagram|snapchat|facebook|call me|contact me)';
end $$;

create or replace function private.conversation_accessible(c private.conversations) returns boolean language sql stable set search_path='' as $$
 select case when c.booking_id is null then true else exists(select 1 from private.bookings b where b.id=c.booking_id and private.booking_chat_active(b.status)) end
$$;
create function private.direct_payment_status(consumer_paid boolean, provider_received boolean) returns text language sql immutable set search_path='' as $$
 select case
  when consumer_paid is true and provider_received is true then 'confirmed_by_both'
  when consumer_paid is false and provider_received is false then 'both_report_unpaid'
  when (consumer_paid is true and provider_received is false) or (consumer_paid is false and provider_received is true) then 'disagreement'
  when consumer_paid is true and provider_received is null then 'consumer_reported_paid'
  when consumer_paid is null and provider_received is true then 'provider_reported_received'
  when (consumer_paid is false and provider_received is null) or (consumer_paid is null and provider_received is false) then 'one_reports_unpaid'
  else 'awaiting_confirmations'
 end
$$;
create function private.booking_json(b private.bookings, viewer uuid) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(b)||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=b.consumer_id),
 'provider_name',(select display_name from private.profiles where id=b.provider_id),
 'chat_open',private.booking_chat_active(b.status),
 'dispute_open',exists(select 1 from private.cases cs where cs.entity_type='completion' and cs.entity_id=b.id and cs.status in ('open','investigating')),
 'obligation', (select (case when viewer=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end)||jsonb_build_object('confirmation_status',case when o.purpose='service' and o.payment_mode='direct' then private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed) else null end) from private.obligations o where o.booking_id=b.id),
 'review',(select to_jsonb(r) from private.reviews r where r.booking_id=b.id),
 'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at) from private.booking_events e where e.booking_id=b.id),'[]'::jsonb))
$$;
create function private.earning_json(e private.earnings) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(e)||jsonb_build_object('booking_id',o.booking_id,'payment_reference',a.reference,'payment_provider',a.provider,'payment_status',a.status,'currency',a.currency,'environment',a.environment,'verified_at',a.verified_at,'reversed_at',a.reversed_at)
 from private.obligations o join private.payment_attempts a on a.id=e.payment_attempt_id where o.id=e.obligation_id
$$;
create function private.message_blocked(body text) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare v text:=lower(normalize(body,NFKC)); stripped text;
begin
 v:=translate(v,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789');
 v:=regexp_replace(v,'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]','','g');
 v:=regexp_replace(v,'\m(at)\M','@','g'); v:=regexp_replace(v,'\m(dot)\M','.','g');
 v:=regexp_replace(v,'\mzero\M','0','g');v:=regexp_replace(v,'\mone\M','1','g');v:=regexp_replace(v,'\mtwo\M','2','g');v:=regexp_replace(v,'\mthree\M','3','g');v:=regexp_replace(v,'\mfour\M','4','g');v:=regexp_replace(v,'\mfive\M','5','g');v:=regexp_replace(v,'\msix\M','6','g');v:=regexp_replace(v,'\mseven\M','7','g');v:=regexp_replace(v,'\meight\M','8','g');v:=regexp_replace(v,'\mnine\M','9','g');
 -- Strip ordinary calendar dates (YYYY-MM-DD, DD/MM/YYYY) and clock times (HH:MM)
 -- before checking for contiguous phone-number digit sequences (#39).
 stripped:=regexp_replace(v,'\m[0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?\M',' ','g');
 return stripped ~ '(^|[^0-9a-z])(\+?92|0)[[:space:]().-]*3([[:space:]().-]*[0-9]){9}([^0-9]|$)'
  or stripped ~ '(^|[^0-9a-z])\+?([0-9][[:space:]().-]*){8,}([^0-9]|$)'
  or v~'[a-z0-9._%+-]+[[:space:]]*@[[:space:]]*[a-z0-9.-]+[[:space:]]*\.[[:space:]]*[a-z]{2,}'
  or v~'(https?://|www\.|wa\.me/|t\.me/|@[a-z0-9_]{3,})'
  or v~'(whatsapp|telegram|instagram|snapchat|facebook|call me|contact me)';
end $$;

create or replace function private.direct_payment_status(consumer_paid boolean, provider_received boolean) returns text language sql immutable set search_path='' as $$
 select case
  when consumer_paid is true and provider_received is true then 'confirmed_by_both'
  when consumer_paid is false and provider_received is false then 'both_report_unpaid'
  when (consumer_paid is true and provider_received is false) or (consumer_paid is false and provider_received is true) then 'disagreement'
  when consumer_paid is true and provider_received is null then 'consumer_reported_paid'
  when consumer_paid is null and provider_received is true then 'provider_reported_received'
  when (consumer_paid is false and provider_received is null) or (consumer_paid is null and provider_received is false) then 'one_reports_unpaid'
  else 'awaiting_confirmations'
 end
$$;
create function private.booking_json(b private.bookings, viewer uuid) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(b)||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=b.consumer_id),
 'provider_name',(select display_name from private.profiles where id=b.provider_id),
 'chat_open',private.booking_chat_active(b.status),
 'dispute_open',exists(select 1 from private.cases cs where cs.entity_type='completion' and cs.entity_id=b.id and cs.status in ('open','investigating')),
 'obligation', (select (case when viewer=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end)||jsonb_build_object('confirmation_status',case when o.purpose='service' and o.payment_mode='direct' then private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed) else null end) from private.obligations o where o.booking_id=b.id),
 'review',(select to_jsonb(r) from private.reviews r where r.booking_id=b.id),
 'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at) from private.booking_events e where e.booking_id=b.id),'[]'::jsonb))
$$;
create function private.earning_json(e private.earnings) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(e)||jsonb_build_object('booking_id',o.booking_id,'payment_reference',a.reference,'payment_provider',a.provider,'payment_status',a.status,'currency',a.currency,'environment',a.environment,'verified_at',a.verified_at,'reversed_at',a.reversed_at)
 from private.obligations o join private.payment_attempts a on a.id=e.payment_attempt_id where o.id=e.obligation_id
$$;
create function private.message_blocked(body text) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare v text:=lower(normalize(body,NFKC)); stripped text;
begin
 v:=translate(v,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789');
 v:=regexp_replace(v,'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]','','g');
 v:=regexp_replace(v,'\m(at)\M','@','g'); v:=regexp_replace(v,'\m(dot)\M','.','g');
 v:=regexp_replace(v,'\mzero\M','0','g');v:=regexp_replace(v,'\mone\M','1','g');v:=regexp_replace(v,'\mtwo\M','2','g');v:=regexp_replace(v,'\mthree\M','3','g');v:=regexp_replace(v,'\mfour\M','4','g');v:=regexp_replace(v,'\mfive\M','5','g');v:=regexp_replace(v,'\msix\M','6','g');v:=regexp_replace(v,'\mseven\M','7','g');v:=regexp_replace(v,'\meight\M','8','g');v:=regexp_replace(v,'\mnine\M','9','g');
 -- Strip ordinary calendar dates (YYYY-MM-DD, DD/MM/YYYY) and clock times (HH:MM)
 -- before checking for contiguous phone-number digit sequences (#39).
 stripped:=regexp_replace(v,'\m[0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?\M',' ','g');
 return stripped ~ '(^|[^0-9a-z])(\+?92|0)[[:space:]().-]*3([[:space:]().-]*[0-9]){9}([^0-9]|$)'
  or stripped ~ '(^|[^0-9a-z])\+?([0-9][[:space:]().-]*){8,}([^0-9]|$)'
  or v~'[a-z0-9._%+-]+[[:space:]]*@[[:space:]]*[a-z0-9.-]+[[:space:]]*\.[[:space:]]*[a-z]{2,}'
  or v~'(https?://|www\.|wa\.me/|t\.me/|@[a-z0-9_]{3,})'
  or v~'(whatsapp|telegram|instagram|snapchat|facebook|call me|contact me)';
end $$;

create or replace function private.booking_json(b private.bookings, viewer uuid) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(b)||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=b.consumer_id),
 'provider_name',(select display_name from private.profiles where id=b.provider_id),
 'chat_open',private.booking_chat_active(b.status),
 'dispute_open',exists(select 1 from private.cases cs where cs.entity_type='completion' and cs.entity_id=b.id and cs.status in ('open','investigating')),
 'obligation', (select (case when viewer=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end)||jsonb_build_object('confirmation_status',case when o.purpose='service' and o.payment_mode='direct' then private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed) else null end) from private.obligations o where o.booking_id=b.id),
 'review',(select to_jsonb(r) from private.reviews r where r.booking_id=b.id),
 'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at) from private.booking_events e where e.booking_id=b.id),'[]'::jsonb))
$$;
create function private.earning_json(e private.earnings) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(e)||jsonb_build_object('booking_id',o.booking_id,'payment_reference',a.reference,'payment_provider',a.provider,'payment_status',a.status,'currency',a.currency,'environment',a.environment,'verified_at',a.verified_at,'reversed_at',a.reversed_at)
 from private.obligations o join private.payment_attempts a on a.id=e.payment_attempt_id where o.id=e.obligation_id
$$;
create function private.message_blocked(body text) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare v text:=lower(normalize(body,NFKC)); stripped text;
begin
 v:=translate(v,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789');
 v:=regexp_replace(v,'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]','','g');
 v:=regexp_replace(v,'\m(at)\M','@','g'); v:=regexp_replace(v,'\m(dot)\M','.','g');
 v:=regexp_replace(v,'\mzero\M','0','g');v:=regexp_replace(v,'\mone\M','1','g');v:=regexp_replace(v,'\mtwo\M','2','g');v:=regexp_replace(v,'\mthree\M','3','g');v:=regexp_replace(v,'\mfour\M','4','g');v:=regexp_replace(v,'\mfive\M','5','g');v:=regexp_replace(v,'\msix\M','6','g');v:=regexp_replace(v,'\mseven\M','7','g');v:=regexp_replace(v,'\meight\M','8','g');v:=regexp_replace(v,'\mnine\M','9','g');
 -- Strip ordinary calendar dates (YYYY-MM-DD, DD/MM/YYYY) and clock times (HH:MM)
 -- before checking for contiguous phone-number digit sequences (#39).
 stripped:=regexp_replace(v,'\m[0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?\M',' ','g');
 return stripped ~ '(^|[^0-9a-z])(\+?92|0)[[:space:]().-]*3([[:space:]().-]*[0-9]){9}([^0-9]|$)'
  or stripped ~ '(^|[^0-9a-z])\+?([0-9][[:space:]().-]*){8,}([^0-9]|$)'
  or v~'[a-z0-9._%+-]+[[:space:]]*@[[:space:]]*[a-z0-9.-]+[[:space:]]*\.[[:space:]]*[a-z]{2,}'
  or v~'(https?://|www\.|wa\.me/|t\.me/|@[a-z0-9_]{3,})'
  or v~'(whatsapp|telegram|instagram|snapchat|facebook|call me|contact me)';
end $$;

create or replace function private.message_blocked(body text) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare v text:=lower(normalize(body,NFKC)); stripped text;
begin
 v:=translate(v,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789');
 v:=regexp_replace(v,'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]','','g');
 v:=regexp_replace(v,'\m(at)\M','@','g'); v:=regexp_replace(v,'\m(dot)\M','.','g');
 v:=regexp_replace(v,'\mzero\M','0','g');v:=regexp_replace(v,'\mone\M','1','g');v:=regexp_replace(v,'\mtwo\M','2','g');v:=regexp_replace(v,'\mthree\M','3','g');v:=regexp_replace(v,'\mfour\M','4','g');v:=regexp_replace(v,'\mfive\M','5','g');v:=regexp_replace(v,'\msix\M','6','g');v:=regexp_replace(v,'\mseven\M','7','g');v:=regexp_replace(v,'\meight\M','8','g');v:=regexp_replace(v,'\mnine\M','9','g');
 -- Strip ordinary calendar dates (YYYY-MM-DD, DD/MM/YYYY) and clock times (HH:MM)
 -- before checking for contiguous phone-number digit sequences (#39).
 stripped:=regexp_replace(v,'\m[0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4}\M',' ','g');
 stripped:=regexp_replace(stripped,'\m[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?\M',' ','g');
 return stripped ~ '(^|[^0-9a-z])(\+?92|0)[[:space:]().-]*3([[:space:]().-]*[0-9]){9}([^0-9]|$)'
  or stripped ~ '(^|[^0-9a-z])\+?([0-9][[:space:]().-]*){8,}([^0-9]|$)'
  or v~'[a-z0-9._%+-]+[[:space:]]*@[[:space:]]*[a-z0-9.-]+[[:space:]]*\.[[:space:]]*[a-z]{2,}'
  or v~'(https?://|www\.|wa\.me/|t\.me/|@[a-z0-9_]{3,})'
  or v~'(whatsapp|telegram|instagram|snapchat|facebook|call me|contact me)';
end $$;

create or replace function private.retention_context(kind text, target uuid)
returns table(entity_type text, entity_id uuid) language sql stable
security invoker set search_path='' as $$
 with recursive context(entity_type,entity_id) as (
  select kind,target
  union
  select link.entity_type,link.entity_id from context x cross join lateral (
   select 'conversation'::text,m.conversation_id from private.messages m where x.entity_type='message' and m.id=x.entity_id
   union all select 'account',m.sender_id from private.messages m where x.entity_type='message' and m.id=x.entity_id
   union all select 'booking',c.booking_id from private.conversations c where x.entity_type='conversation' and c.id=x.entity_id
   union all select 'listing',c.listing_id from private.conversations c where x.entity_type='conversation' and c.id=x.entity_id
   union all select 'account',u from private.conversations c cross join lateral unnest(array[c.consumer_id,c.provider_id]) u where x.entity_type='conversation' and c.id=x.entity_id
   union all select 'account',u from private.bookings b cross join lateral unnest(array[b.consumer_id,b.provider_id]) u where x.entity_type in ('booking','completion') and b.id=x.entity_id
   union all select 'completion',b.id from private.bookings b where x.entity_type='booking' and b.id=x.entity_id
   union all select 'booking',b.id from private.bookings b where x.entity_type='completion' and b.id=x.entity_id
   union all select 'listing',b.listing_id from private.bookings b where x.entity_type in ('booking','completion') and b.id=x.entity_id
   union all select 'payment',a.id from private.obligations o join private.payment_attempts a on a.obligation_id=o.id where x.entity_type in ('booking','completion') and o.booking_id=x.entity_id
   union all select 'review',r.id from private.reviews r where x.entity_type in ('booking','completion') and r.booking_id=x.entity_id
   union all select 'conversation',c.id from private.conversations c where x.entity_type in ('booking','completion') and c.booking_id=x.entity_id
   union all select 'booking',o.booking_id from private.payment_attempts a join private.obligations o on o.id=a.obligation_id where x.entity_type='payment' and a.id=x.entity_id
   union all select 'booking',r.booking_id from private.reviews r where x.entity_type='review' and r.id=x.entity_id
   union all select f.entity_type,f.entity_id from private.files f where x.entity_type='file' and f.id=x.entity_id
   union all select 'account',f.owner_id from private.files f where x.entity_type='file' and f.id=x.entity_id
   -- Listing evidence is attached to a revision; reports identify the listing.
   union all select 'listing',r.listing_id from private.listing_revisions r where x.entity_type='listing' and r.id=x.entity_id
   union all select 'account',a.user_id from private.provider_applications a where x.entity_type='provider' and a.id=x.entity_id
   union all select 'account',a.user_id from private.appeals a where x.entity_type='appeal' and a.id=x.entity_id
   union all select c.entity_type,c.entity_id from private.cases c where x.entity_type='case' and c.id=x.entity_id
   -- Resource/identity evidence can be needed for a related service dispute.
   union all select 'booking',b.id from private.files f join private.bookings b on
    (f.entity_type='listing' and b.revision_id=f.entity_id) or (f.entity_type='provider' and b.provider_id=f.owner_id)
    where x.entity_type='file' and f.id=x.entity_id
  ) link(entity_type,entity_id) where link.entity_id is not null
 ) select * from context
$$;

create or replace function private.retention_held(kind text, target uuid)
returns boolean language sql stable security invoker set search_path='' as $$
 with policy as (
  select record_retention_days from private.policy_versions where approved and effective_at<=now()
  order by effective_at desc,revision desc limit 1
 ), context as (select * from private.retention_context(kind,target))
 select not exists(select 1 from policy) or exists(
  select 1 from private.cases c where
   (c.status in ('open','investigating') or coalesce(c.resolved_at,c.created_at)>now()-((select record_retention_days from policy)*interval '1 day'))
   and (exists(select 1 from context x where x.entity_type=c.entity_type and x.entity_id=c.entity_id)
    or exists(select 1 from context x where x.entity_type='case' and x.entity_id=c.id)
    or exists(select 1 from context x join private.messages m on m.conversation_id=x.entity_id where x.entity_type='conversation' and c.entity_type='message' and m.id=c.entity_id))
 ) or exists(
  select 1 from context x join private.appeals a on a.id=x.entity_id where x.entity_type='appeal'
   and (a.status='pending' or coalesce(a.reviewed_at,a.created_at)>now()-((select record_retention_days from policy)*interval '1 day'))
 )
$$;

create or replace function private.pnc_read(action text, data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare u uuid:=private.require_user(); result jsonb; target uuid; l private.listings; b private.bookings; c private.conversations;
 lim integer:=least(greatest(coalesce((data->>'limit')::integer,20),1),50); off integer:=greatest(coalesce((data->>'offset')::integer,0),0);
 lat double precision; lng double precision; radius double precision; v private.vehicles; begins timestamptz; ends timestamptz; reason text; f private.files; cs private.cases;
begin
 if jsonb_typeof(data)<>'object' or length(data::text)>32768 or off>1000000 then raise exception 'INVALID_REQUEST: Invalid query.'; end if;
 if data ? 'id' then target:=(data->>'id')::uuid; end if;
 case action
 when 'me' then
  select to_jsonb(p)||jsonb_build_object('is_admin',private.is_admin(u),'provider_application',(select to_jsonb(a)-'identity_number' from private.provider_applications a where a.user_id=u),
   'restrictions',coalesce((select jsonb_agg(to_jsonb(r)||jsonb_build_object('fine',(select to_jsonb(o)-'fee_basis_points' from private.obligations o where o.restriction_id=r.id))) from private.restrictions r where r.user_id=u and r.active),'[]'::jsonb)) into result from private.profiles p where p.id=u;
 when 'config' then
  select to_jsonb(c)||jsonb_build_object('policy',(select to_jsonb(p)-'approved_by'-'reason' from private.policy_versions p where p.approved and p.effective_at<=now() order by p.effective_at desc,p.revision desc limit 1)) into result from private.runtime_config c where c.id;
 when 'vehicles' then select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.vehicles where user_id=u and not archived order by created_at limit lim offset off) x;
 when 'resources' then
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('blackouts',coalesce((select jsonb_agg(to_jsonb(k)) from private.blackouts k where k.resource_id=x.id and k.ends_at>now()),'[]'::jsonb))),'[]'::jsonb) into result
  from (select * from private.resources where owner_id=u and (target is null or id=target) order by created_at limit lim offset off) x;
 when 'provider_application' then
  select to_jsonb(a)||jsonb_build_object('files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='provider' and f.entity_id=a.id and f.removed_at is null),'[]'::jsonb),
   'history',coalesce((select jsonb_agg(jsonb_build_object('action',h.action,'detail',h.detail,'created_at',h.created_at) order by h.created_at) from private.audit h where h.entity_type='provider' and h.entity_id=a.id),'[]'::jsonb)) into result
  from private.provider_applications a where a.user_id=u;
 when 'provider_listings' then
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('revisions',coalesce((select jsonb_agg(to_jsonb(r)-'location'||jsonb_build_object('latitude',extensions.st_y(r.location::extensions.geometry),'longitude',extensions.st_x(r.location::extensions.geometry),
   'resource_ids',(select jsonb_agg(q.resource_id) from private.listing_resources q where q.revision_id=r.id),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='listing' and f.entity_id=r.id and f.removed_at is null),'[]'::jsonb)) order by r.version desc) from private.listing_revisions r where r.listing_id=x.id),'[]'::jsonb))),'[]'::jsonb) into result
  from (select * from private.listings where owner_id=u and (not(data ? 'listing_id') or id=(data->>'listing_id')::uuid) order by created_at desc limit lim offset off) x;
 when 'search' then
  lat:=coalesce((data->>'latitude')::double precision,31.5204); lng:=coalesce((data->>'longitude')::double precision,74.3587);
  radius:=least(greatest(coalesce((data->>'radius_km')::double precision,10),0.1),100);
  if lat not between -90 and 90 or lng not between -180 and 180 then raise exception 'INVALID_LOCATION: Choose a valid location.'; end if;
  if data ? 'vehicle_id' then select * into v from private.vehicles where id=(data->>'vehicle_id')::uuid and user_id=u and not archived; if v.id is null then raise exception 'VEHICLE_NOT_FOUND: Select your own vehicle.'; end if; end if;
  begins:=(data->>'starts_at')::timestamptz; ends:=(data->>'ends_at')::timestamptz;
  if (begins is null)<>(ends is null) or (begins is not null and (begins<=now() or begins>=ends or ends-begins>interval '7 days')) then raise exception 'INVALID_INTERVAL: Choose a future interval up to seven days.'; end if;
  select coalesce(jsonb_agg(x.item order by x.sort_value,x.id),'[]'::jsonb) into result from (
   select l.id, private.listing_json(l)||jsonb_build_object('distance_km',round((extensions.st_distance(r.location,extensions.st_setsrid(extensions.st_makepoint(lng,lat),4326)::extensions.geography)/1000)::numeric,2)) item,
   case when data->>'sort'='price' then r.rate_minor::double precision/r.unit_minutes else extensions.st_distance(r.location,extensions.st_setsrid(extensions.st_makepoint(lng,lat),4326)::extensions.geography) end sort_value
   from private.listings l join private.listing_revisions r on r.id=l.approved_revision_id
   where private.listing_eligible(l) and extensions.st_dwithin(r.location,extensions.st_setsrid(extensions.st_makepoint(lng,lat),4326)::extensions.geography,radius*1000)
    and (coalesce(data->>'service_type','all')='all' or r.service_type=data->>'service_type')
    and (coalesce(data->>'area','')='' or r.address ilike '%'||left(data->>'area',100)||'%' or r.title ilike '%'||left(data->>'area',100)||'%')
    and (not(data ? 'max_hourly_minor') or r.rate_minor::numeric*60/r.unit_minutes<=(data->>'max_hourly_minor')::numeric)
    and (v.id is null or (v.category=any(r.vehicle_types) and (r.service_type='parking' or (v.electric and not exists(select 1 from private.listing_resources q join private.resources s on s.id=q.resource_id where q.revision_id=r.id and s.kind='charging' and s.connector is distinct from v.connector)))))
    and (begins is null or not exists(select 1 from private.listing_resources q join private.resources s on s.id=q.resource_id where q.revision_id=r.id and (not private.resource_open(s.id,begins,ends) or private.peak_occupancy(s.id,begins,ends+(coalesce((select turnaround_minutes from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1),0)*interval '1 minute'))+q.quantity>s.capacity)))
   order by sort_value,l.id limit lim offset off
  ) x;
 when 'listing' then
  select * into l from private.listings where id=target;
  if l.id is null or l.approved_revision_id is null or (not private.listing_eligible(l) and l.owner_id<>u and not exists(select 1 from private.favourites where user_id=u and listing_id=l.id)) then raise exception 'LISTING_NOT_FOUND: The listing is unavailable.'; end if;
  begins:=(data->>'starts_at')::timestamptz; ends:=(data->>'ends_at')::timestamptz;
  if (begins is not null and ends is not null) and (begins<=now() or begins>=ends or ends-begins>interval '7 days') then begins:=null; ends:=null; end if;
  result:=private.listing_json(l)||jsonb_build_object('saved',exists(select 1 from private.favourites where user_id=u and listing_id=l.id),
   'access_summary',(select access_instructions from private.listing_revisions where id=l.approved_revision_id),
   'interval_evaluated',begins is not null and ends is not null,
   'resources',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'label',s.label,'kind',s.kind,'capacity',s.capacity,'connector',s.connector,'power_kw',s.power_kw,'opening',s.opening,
     'occupied_capacity',case when begins is not null and ends is not null then private.peak_occupancy(s.id,begins,ends+(coalesce((select turnaround_minutes from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1),0)*interval '1 minute')) else null end,
     'remaining_capacity',case when begins is not null and ends is not null then greatest(0,s.capacity-private.peak_occupancy(s.id,begins,ends+(coalesce((select turnaround_minutes from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1),0)*interval '1 minute'))) else null end,
     'open_for_interval',case when begins is not null and ends is not null then private.resource_open(s.id,begins,ends) else null end))
    from private.listing_resources q join private.resources s on s.id=q.resource_id where q.revision_id=l.approved_revision_id),'[]'::jsonb),
   'reviews',coalesce((select jsonb_agg(to_jsonb(x)-'consumer_id'-'booking_id'||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=x.consumer_id))) from (select * from private.reviews where provider_id=l.owner_id and published order by created_at desc limit 20) x),'[]'::jsonb));
 when 'provider_public' then
  if not exists(select 1 from private.provider_applications where user_id=target and status='approved') then raise exception 'PROVIDER_NOT_FOUND: The public provider is unavailable.'; end if;
  select jsonb_build_object('id',p.id,'display_name',p.display_name,'city',p.city,
   'rating',coalesce((select round(avg(rating),2) from private.reviews where provider_id=p.id and published),0),'review_count',(select count(*) from private.reviews where provider_id=p.id and published),
   'listings',coalesce((select jsonb_agg(private.listing_json(l)) from private.listings l where l.owner_id=p.id and private.listing_eligible(l)),'[]'::jsonb),
   'reviews',coalesce((select jsonb_agg(to_jsonb(x)-'consumer_id'-'booking_id'||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=x.consumer_id))) from (select * from private.reviews where provider_id=p.id and published order by created_at desc limit 20) x),'[]'::jsonb)) into result from private.profiles p where p.id=target;
 when 'favourites' then select coalesce(jsonb_agg(private.listing_json(l) order by f.created_at desc),'[]'::jsonb) into result from private.favourites f join private.listings l on l.id=f.listing_id where f.user_id=u;
 when 'bookings','provider_bookings' then
  select coalesce(jsonb_agg(private.booking_json(x,u) order by x.created_at desc),'[]'::jsonb) into result from (
   select * from private.bookings where (case when action='provider_bookings' then provider_id=u else consumer_id=u end)
   and (coalesce(data->>'status','all')='all' or status=data->>'status') order by created_at desc limit lim offset off
  ) x;
 when 'booking' then
  select * into b from private.bookings where id=target and (consumer_id=u or provider_id=u); if b.id is null then raise exception 'FORBIDDEN: This booking is not yours.' using errcode='42501'; end if;
  result:=private.booking_json(b,u);
 when 'directions_context' then
  select * into b from private.bookings where id=target and consumer_id=u and status in ('confirmed','checked_in','in_progress','completion_pending');
  if b.id is null then raise exception 'FORBIDDEN: Directions require an authorised confirmed booking.' using errcode='42501'; end if;
  result:=jsonb_build_object('booking_id',b.id,'latitude',b.snapshot->'listing'->'latitude','longitude',b.snapshot->'listing'->'longitude','address',b.snapshot->'listing'->'address','access_instructions',b.snapshot->'access_instructions');
 when 'restrictions' then
  select coalesce(jsonb_agg(to_jsonb(r)||jsonb_build_object('fine',(select to_jsonb(o)-'fee_basis_points' from private.obligations o where o.restriction_id=r.id),
   'appeals',coalesce((select jsonb_agg(to_jsonb(a)||jsonb_build_object('files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='appeal' and f.entity_id=a.id and f.removed_at is null and f.superseded_at is null),'[]'::jsonb)) order by created_at desc) from private.appeals a where a.restriction_id=r.id),'[]'::jsonb)) order by r.created_at desc),'[]'::jsonb) into result from private.restrictions r where r.user_id=u;
 when 'obligations' then
  select coalesce(jsonb_agg(to_jsonb(x)-'fee_basis_points'||jsonb_build_object(
   'confirmation_status',case when x.purpose='service' and x.payment_mode='direct' then private.direct_payment_status(x.consumer_confirmed,x.provider_confirmed) else null end,
   'provider_name',(select display_name from private.profiles where id=x.provider_id),
   'listing_title',(select b.snapshot->'listing'->>'title' from private.bookings b where b.id=x.booking_id),
   'starts_at',(select b.starts_at from private.bookings b where b.id=x.booking_id),
   'ends_at',(select b.ends_at from private.bookings b where b.id=x.booking_id),
   'attempts',coalesce((select jsonb_agg(to_jsonb(a)-'checkout'-'evidence_digest') from private.payment_attempts a where a.obligation_id=x.id),'[]'::jsonb))),'[]'::jsonb) into result
  from (select * from private.obligations where consumer_id=u order by created_at desc limit lim offset off) x;
 when 'payment_context' then
  select to_jsonb(o)||jsonb_build_object('email',(select email from auth.users where id=u),'attempts',coalesce((select jsonb_agg(to_jsonb(a) order by created_at desc) from private.payment_attempts a where a.obligation_id=o.id),'[]'::jsonb)) into result from private.obligations o where o.id=target and o.consumer_id=u;
  if result is null then raise exception 'FORBIDDEN: This payment obligation is not yours.' using errcode='42501'; end if;
 when 'payment_attempt' then
  select to_jsonb(a)-'evidence_digest'-'checkout' into result from private.payment_attempts a where a.id=target and a.consumer_id=u;
  if result is null then raise exception 'FORBIDDEN: This payment attempt is not yours.' using errcode='42501'; end if;
 when 'provider_dashboard' then
  if not exists(select 1 from private.provider_applications where user_id=u and status in ('approved','suspended')) then
   raise exception 'PROVIDER_NOT_APPROVED: Approved provider privileges are required.' using errcode='42501';
  end if;
  result:=jsonb_build_object(
   'suspended',exists(select 1 from private.provider_applications where user_id=u and status='suspended') or exists(select 1 from private.restrictions where user_id=u and active and reason in ('provider_suspension','suspension')),
   'pending',(select count(*) from private.bookings where provider_id=u and status='pending' and expires_at>now()),
   'confirmed',(select count(*) from private.bookings where provider_id=u and status='confirmed'),
   'checked_in',(select count(*) from private.bookings where provider_id=u and status='checked_in'),
   'in_progress',(select count(*) from private.bookings where provider_id=u and status='in_progress'),
   'completion_pending',(select count(*) from private.bookings where provider_id=u and status='completion_pending'),
   'completed',(select count(*) from private.bookings where provider_id=u and status='completed'),
   'published_listings',(select count(*) from private.listings l where l.owner_id=u and private.listing_eligible(l)),
   'pending_listings',(select count(*) from private.listing_revisions r join private.listings l on l.id=r.listing_id where l.owner_id=u and r.status='pending'));
 when 'earnings_export' then
  result:=jsonb_build_object('entries',coalesce((select jsonb_agg(private.earning_json(e)) from private.earnings e where e.provider_id=u),'[]'::jsonb),
   'direct_payments',coalesce((select jsonb_agg(to_jsonb(o)||jsonb_build_object('confirmation_status',private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed),'consumer_name',(select display_name from private.profiles where id=o.consumer_id),'listing_title',(select b.snapshot->'listing'->>'title' from private.bookings b where b.id=o.booking_id))) from private.obligations o where o.provider_id=u and o.purpose='service' and o.payment_mode='direct'),'[]'::jsonb),
   'settlements',coalesce((select jsonb_agg(to_jsonb(s)) from private.settlements s where s.provider_id=u),'[]'::jsonb),'adjustments',coalesce((select jsonb_agg(to_jsonb(a)) from private.adjustments a join private.earnings e on e.id=a.earning_id where e.provider_id=u),'[]'::jsonb));
 when 'admin_settlement_context' then
  perform private.require_admin();target:=(data->>'provider_id')::uuid;
  result:=jsonb_build_object('destination',(select to_jsonb(d) from private.provider_payout_destinations d where d.provider_id=target),'earnings',coalesce((select jsonb_agg(private.earning_json(e)) from private.earnings e where e.provider_id=target and not e.reversed and not exists(select 1 from private.settlement_earnings s where s.earning_id=e.id)),'[]'::jsonb));
 when 'earnings' then
  select jsonb_build_object(
   'gross_minor',coalesce(sum(gross_minor) filter(where not reversed),0),'fee_minor',coalesce(sum(fee_minor) filter(where not reversed),0),'net_minor',coalesce(sum(net_minor) filter(where not reversed),0),
   'settled_minor',coalesce((select sum(amount_minor) from private.settlements where provider_id=u and status='settled'),0),
   'agreed_total_minor',coalesce((select sum(amount_minor) from private.obligations where provider_id=u and purpose='service' and payment_mode='direct'),0),
   'confirmed_by_both_minor',coalesce((select sum(amount_minor) from private.obligations where provider_id=u and purpose='service' and payment_mode='direct' and consumer_confirmed is true and provider_confirmed is true),0),
   'awaiting_confirmation_minor',coalesce((select sum(amount_minor) from private.obligations where provider_id=u and purpose='service' and payment_mode='direct' and not(consumer_confirmed is true and provider_confirmed is true)),0),
   'disagreement_count',(select count(*) from private.obligations where provider_id=u and purpose='service' and payment_mode='direct' and private.direct_payment_status(consumer_confirmed,provider_confirmed)='disagreement'),
   'direct_payments_total',(select count(*) from private.obligations where provider_id=u and purpose='service' and payment_mode='direct'),
   'direct_payments',coalesce((select jsonb_agg(to_jsonb(x)||jsonb_build_object(
     'confirmation_status',private.direct_payment_status(x.consumer_confirmed,x.provider_confirmed),
     'consumer_name',(select display_name from private.profiles where id=x.consumer_id),
     'listing_title',(select b.snapshot->'listing'->>'title' from private.bookings b where b.id=x.booking_id),
     'starts_at',(select b.starts_at from private.bookings b where b.id=x.booking_id),
     'ends_at',(select b.ends_at from private.bookings b where b.id=x.booking_id),
     'completed_at',(select b.completed_at from private.bookings b where b.id=x.booking_id)) order by x.created_at desc)
    from (select * from private.obligations where provider_id=u and purpose='service' and payment_mode='direct' order by created_at desc limit lim offset off) x),'[]'::jsonb),
   'entries',coalesce((select jsonb_agg(private.earning_json(x)) from (select * from private.earnings where provider_id=u order by created_at desc limit lim offset off) x),'[]'::jsonb),
   'settlements',coalesce((select jsonb_agg(to_jsonb(s) order by created_at desc) from private.settlements s where s.provider_id=u),'[]'::jsonb)) into result from private.earnings where provider_id=u;
 when 'conversations' then
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('other_name',(select display_name from private.profiles where id=case when x.consumer_id=u then x.provider_id else x.consumer_id end),
   'booking_status',(select b.status from private.bookings b where b.id=x.booking_id),
   'last_message',(select jsonb_build_object('body',case when m.hidden then 'Message restricted' else m.body end,'created_at',m.created_at) from private.messages m where m.conversation_id=x.id order by m.created_at desc limit 1))),'[]'::jsonb) into result
  from (select * from private.conversations c where (c.consumer_id=u or c.provider_id=u) and private.conversation_accessible(c) order by created_at desc limit lim offset off) x;
 when 'messages' then
  select * into c from private.conversations where id=target and (consumer_id=u or provider_id=u); if c.id is null then raise exception 'FORBIDDEN: This conversation is private.' using errcode='42501'; end if;
  if not private.conversation_accessible(c) then raise exception 'CHAT_CLOSED: This booking chat is no longer accessible. Report an issue from booking history if needed.' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at),'[]'::jsonb) into result from (select id,conversation_id,sender_id,case when hidden then 'Message restricted by moderation' else body end body,hidden,created_at from private.messages where conversation_id=c.id order by created_at desc limit lim offset off) x;
 when 'notifications' then select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from public.pnc_events where user_id=u order by created_at desc limit lim offset off) x;
 when 'cases' then select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.cases where reporter_id=u order by created_at desc limit lim offset off) x;
 when 'case' then
  select * into cs from private.cases where id=target and reporter_id=u; if cs.id is null then raise exception 'FORBIDDEN: This case is not yours.' using errcode='42501'; end if;
  result:=to_jsonb(cs)||jsonb_build_object('events',coalesce((select jsonb_agg(to_jsonb(e) order by created_at) from private.case_events e where e.case_id=cs.id),'[]'::jsonb),'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='case' and f.entity_id=cs.id and f.removed_at is null and f.superseded_at is null),'[]'::jsonb));
 when 'upload_context' then
  if not private.owns_entity(u,data->>'entity_type',(data->>'entity_id')::uuid) then raise exception 'FORBIDDEN: You cannot attach a file to this record.' using errcode='42501'; end if;
  result:=jsonb_build_object('user_id',u,'entity_type',data->>'entity_type','entity_id',data->>'entity_id');
 when 'file_access' then
  select * into f from private.files where id=target and scan_status='clean' and removed_at is null;
  if f.id is null then raise exception 'FILE_NOT_FOUND: This file is unavailable.'; end if;
  if f.owner_id=u then null;
  elsif f.entity_type='listing' and f.category='photo' and exists(select 1 from private.listings l where l.approved_revision_id=f.entity_id and private.listing_eligible(l)) then null;
  else
   perform private.require_admin(); reason:=private.check_text(data->>'purpose',5,500,'Review purpose');
   if f.entity_type in ('appeal','case') and not exists(select 1 from private.files where id=f.id) then raise exception 'FORBIDDEN: No authorised case evidence.'; end if;
   perform private.audit_event(u,'evidence.view',f.entity_type,f.entity_id,jsonb_build_object('file_id',f.id,'purpose',reason));
  end if;
  result:=jsonb_build_object('path',f.path,'mime_type',f.mime_type,'file_id',f.id);
 when 'my_data' then
  result:=jsonb_build_object('profile',(select to_jsonb(p) from private.profiles p where p.id=u),'vehicles',coalesce((select jsonb_agg(to_jsonb(x)) from private.vehicles x where user_id=u),'[]'::jsonb),
   'bookings',coalesce((select jsonb_agg(private.booking_json(x,u)) from private.bookings x where consumer_id=u or provider_id=u),'[]'::jsonb),
   'payments',coalesce((select jsonb_agg(to_jsonb(x)-'evidence_digest'-'checkout') from private.payment_attempts x where consumer_id=u),'[]'::jsonb),
   'provider_application',(select to_jsonb(x) from private.provider_applications x where user_id=u),'reviews',coalesce((select jsonb_agg(to_jsonb(x)) from private.reviews x where consumer_id=u),'[]'::jsonb),
   'messages',coalesce((select jsonb_agg(to_jsonb(x)) from private.messages x join private.conversations c on c.id=x.conversation_id where x.sender_id=u and private.conversation_accessible(c)),'[]'::jsonb));
  perform private.audit_event(u,'account.data_export','account',u);
 when 'admin_dashboard' then
  perform private.require_admin();
  result:=jsonb_build_object(
   'providers',(select count(*) from private.provider_applications where status='pending'),
   'provider_resubmissions',(select count(*) from private.provider_applications where status='pending' and revision>1),
   'listings',(select count(*) from private.listing_revisions where status='pending'),
   'listing_revision_edits',(select count(*) from private.listing_revisions where status='pending' and version>1),
   'appeals',(select count(*) from private.appeals where status='pending'),
   'cases',(select count(*) from private.cases where status in ('open','investigating')),
   'chat_reports_open',(select count(*) from private.cases where status in ('open','investigating') and entity_type in ('message','conversation')),
   'review_reports_open',(select count(*) from private.cases where status in ('open','investigating') and entity_type='review'),
   'completion_disputes_open',(select count(*) from private.cases where status in ('open','investigating') and entity_type='completion'),
   'payments',(select count(*) from private.payment_attempts where status in ('unknown','pending','initiated') and created_at<now()-interval '15 minutes'),
   'active_restrictions',(select count(*) from private.restrictions where active),
   'approved_listings',(select count(*) from private.listings where approved_revision_id is not null and not archived),
   'completed_bookings',(select count(*) from private.bookings where status='completed'),
   'total_bookings',(select count(*) from private.bookings),
   'active_bookings',(select count(*) from private.bookings where status in ('pending','confirmed','checked_in','in_progress','completion_pending')),
   'total_users',(select count(*) from private.profiles where account_state='active'),
   'suspended_users',(select count(distinct user_id) from private.restrictions where active and reason in ('suspension','provider_suspension')),
   'payment_disagreements',(select count(*) from private.obligations where purpose='service' and payment_mode='direct' and private.direct_payment_status(consumer_confirmed,provider_confirmed)='disagreement' and admin_resolution is null),
   'both_unpaid_count',(select count(*) from private.obligations where purpose='service' and payment_mode='direct' and private.direct_payment_status(consumer_confirmed,provider_confirmed)='both_report_unpaid'),
   'confirmed_by_both_count',(select count(*) from private.obligations where purpose='service' and payment_mode='direct' and consumer_confirmed is true and provider_confirmed is true),
   'confirmed_by_both_minor',(select coalesce(sum(amount_minor),0) from private.obligations where purpose='service' and payment_mode='direct' and consumer_confirmed is true and provider_confirmed is true),
   'awaiting_payment_confirmations',(select count(*) from private.obligations where purpose='service' and payment_mode='direct' and private.direct_payment_status(consumer_confirmed,provider_confirmed) in ('awaiting_confirmations','consumer_reported_paid','provider_reported_received','one_reports_unpaid')));
 when 'admin_priority_queue' then
  perform private.require_admin();
  with q as (
   select o.id, o.booking_id entity_id, 'payment_disagreement' kind, 'Payment Disagreement' category,
    coalesce(b.snapshot->'listing'->>'title','Booking')||' · PKR '||(o.amount_minor/100)||' · Consumer: '||case when o.consumer_confirmed is true then 'Yes' else 'No' end||' vs Provider: '||case when o.provider_confirmed is true then 'Yes' else 'No' end subject,
    coalesce(o.provider_confirmed_at,o.consumer_confirmed_at,o.created_at) submitted_at, 'disagreement' status, 1 urgency
   from private.obligations o left join private.bookings b on b.id=o.booking_id
   where o.purpose='service' and o.payment_mode='direct' and private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)='disagreement' and o.admin_resolution is null
   union all
   select pa.id, pa.id entity_id, 'providers' kind, 'Provider KYC' category,
    pa.legal_name||' ('||coalesce((select display_name from private.profiles where id=pa.user_id),'Applicant')||') · Rev '||pa.revision subject,
    pa.updated_at submitted_at, pa.status, 2 urgency
   from private.provider_applications pa where pa.status='pending'
   union all
   select lr.id, lr.id entity_id, 'listings' kind, 'Listing Review' category,
    lr.title||' · '||initcap(replace(lr.service_type,'_',' '))||' (PKR '||(lr.rate_minor/100)||'/'||lr.unit_minutes||'m)' subject,
    lr.created_at submitted_at, lr.status, 3 urgency
   from private.listing_revisions lr where lr.status='pending'
   union all
   select ap.id, ap.id entity_id, 'appeals' kind, '3-Strike Appeal' category,
    coalesce((select display_name from private.profiles where id=ap.user_id),'Consumer')||' · '||coalesce((select consecutive_strikes from private.profiles where id=ap.user_id),3)||'/3 Strikes · Booking restriction active' subject,
    ap.created_at submitted_at, ap.status, 4 urgency
   from private.appeals ap where ap.status='pending'
   union all
   select cs.id, cs.id entity_id, 'cases' kind,
    case when cs.entity_type in ('message','conversation') then 'Chat Report' when cs.entity_type='completion' then 'Completion Dispute' when cs.entity_type='review' then 'Review Report' else 'Case Report' end category,
    cs.category||' · '||coalesce((select display_name from private.profiles where id=cs.reporter_id),'User') subject,
    cs.created_at submitted_at, cs.status, 5 urgency
   from private.cases cs where cs.status in ('open','investigating')
  )
  select coalesce(jsonb_agg(to_jsonb(x) order by x.urgency, x.submitted_at desc),'[]'::jsonb) into result
  from (select * from q order by urgency, submitted_at desc limit lim offset off) x;
 when 'admin_payment_confirmations' then
  perform private.require_admin();
  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_rank, x.created_at desc),'[]'::jsonb) into result
  from (
   select o.id, o.booking_id, o.consumer_id, o.provider_id, o.amount_minor, o.currency, o.status,
    o.consumer_confirmed, o.consumer_confirmed_at, o.consumer_payment_note,
    o.provider_confirmed, o.provider_confirmed_at, o.provider_payment_note,
    o.admin_resolution, o.admin_resolution_reason, o.admin_resolved_by, o.admin_resolved_at,
    o.created_at,
    private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed) confirmation_status,
    (select display_name from private.profiles where id=o.consumer_id) consumer_name,
    (select display_name from private.profiles where id=o.provider_id) provider_name,
    (select b.snapshot->'listing'->>'title' from private.bookings b where b.id=o.booking_id) listing_title,
    (select b.completed_at from private.bookings b where b.id=o.booking_id) completed_at,
    (select cs.id from private.cases cs where cs.entity_type in ('booking','payment') and cs.entity_id in (o.booking_id, o.id) and cs.status in ('open','investigating') order by cs.created_at desc limit 1) open_case_id,
    coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f join private.cases cs on cs.id=f.entity_id where f.entity_type='case' and f.removed_at is null and cs.entity_type in ('booking','payment') and cs.entity_id in (o.booking_id, o.id)),'[]'::jsonb) case_files,
    case private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)
     when 'disagreement' then 1 when 'both_report_unpaid' then 2 when 'one_reports_unpaid' then 3
     when 'consumer_reported_paid' then 4 when 'provider_reported_received' then 5
     when 'awaiting_confirmations' then 6 else 7 end sort_rank
   from private.obligations o
   where o.purpose='service' and o.payment_mode='direct'
    and (coalesce(data->>'status','all')='all' or private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)=data->>'status')
   order by sort_rank, o.created_at desc limit lim offset off
  ) x;
 when 'admin_providers' then
  perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'identity_number'-'permission_description'||jsonb_build_object('display_name',(select display_name from private.profiles where id=x.user_id))),'[]'::jsonb) into result
  from (select * from private.provider_applications where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_provider' then
  perform private.require_admin(); reason:=private.check_text(data->>'purpose',5,500,'Review purpose');
  select to_jsonb(a)||jsonb_build_object(
   'display_name',(select display_name from private.profiles where id=a.user_id),
   'active_suspension_id',(select r.id from private.restrictions r where r.user_id=a.user_id and r.active and r.reason='provider_suspension' order by r.created_at desc limit 1),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='provider' and f.entity_id=a.id and f.removed_at is null),'[]'::jsonb),
   'revisions',coalesce((select jsonb_agg(to_jsonb(h) order by h.revision) from private.provider_application_revisions h where h.application_id=a.id),'[]'::jsonb)) into result from private.provider_applications a where a.id=target;
  perform private.audit_event(u,'provider.evidence_review','provider',target,jsonb_build_object('purpose',reason));
 when 'admin_listings' then
  perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'location'||jsonb_build_object(
   'owner_name',(select p.display_name from private.listings l join private.profiles p on p.id=l.owner_id where l.id=x.listing_id),
   'paused_by_owner',(select l.paused_by_owner from private.listings l where l.id=x.listing_id),
   'listing_active',(select l.active from private.listings l where l.id=x.listing_id))),'[]'::jsonb) into result
  from (select * from private.listing_revisions where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_listing' then
  perform private.require_admin(); select to_jsonb(r)-'location'||jsonb_build_object(
   'latitude',extensions.st_y(r.location::extensions.geometry),'longitude',extensions.st_x(r.location::extensions.geometry),
   'owner_name',(select p.display_name from private.listings l join private.profiles p on p.id=l.owner_id where l.id=r.listing_id),
   'paused_by_owner',(select l.paused_by_owner from private.listings l where l.id=r.listing_id),
   'listing_active',(select l.active from private.listings l where l.id=r.listing_id),
   'listing_archived',(select l.archived from private.listings l where l.id=r.listing_id),
   'resources',(select jsonb_agg(to_jsonb(s)) from private.listing_resources q join private.resources s on s.id=q.resource_id where q.revision_id=r.id),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='listing' and f.entity_id=r.id and f.removed_at is null),'[]'::jsonb)) into result from private.listing_revisions r where r.id=target;
 when 'admin_appeals' then
  perform private.require_admin();
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object(
   'consumer_name',(select display_name from private.profiles where id=x.user_id),
   'consecutive_strikes',(select consecutive_strikes from private.profiles where id=x.user_id),
   'file_count',(select count(*) from private.files f where f.entity_type='appeal' and f.entity_id=x.id and f.removed_at is null))),'[]'::jsonb) into result
  from (select * from private.appeals where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_appeal' then
  perform private.require_admin();
  select to_jsonb(a)||jsonb_build_object(
   'consumer_name',(select display_name from private.profiles where id=a.user_id),
   'consecutive_strikes',(select consecutive_strikes from private.profiles where id=a.user_id),
   'other_active_restrictions',(select count(*) from private.restrictions r2 where r2.user_id=a.user_id and r2.active and r2.reason<>'cancellation'),
   'qualifying_cancellations',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'listing_title',b.snapshot->'listing'->>'title','updated_at',b.updated_at,'starts_at',b.starts_at,'reason',b.cancellation_reason) order by b.updated_at desc) from (select * from private.bookings where consumer_id=a.user_id and strike_applied order by updated_at desc limit 3) b),'[]'::jsonb),
   'restriction',(select to_jsonb(r) from private.restrictions r where r.id=a.restriction_id),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='appeal' and f.entity_id=a.id and f.removed_at is null),'[]'::jsonb)) into result from private.appeals a where a.id=target;
 when 'admin_cases' then
  perform private.require_admin();
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object(
   'reporter_name',(select display_name from private.profiles where id=x.reporter_id),
   'assigned_name',(select display_name from private.profiles where id=x.assigned_to))),'[]'::jsonb) into result
  from (select * from private.cases where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_case' then
  perform private.require_admin(); reason:=private.check_text(data->>'purpose',5,500,'Review purpose');
  select * into cs from private.cases where id=target; if cs.id is null then raise exception 'CASE_NOT_FOUND: This case is unavailable.'; end if;
  result:=to_jsonb(cs)||jsonb_build_object('events',coalesce((select jsonb_agg(to_jsonb(e) order by created_at) from private.case_events e where case_id=cs.id),'[]'::jsonb),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='case' and f.entity_id=cs.id and f.removed_at is null),'[]'::jsonb));
  if cs.entity_type='message' then result:=result||jsonb_build_object('reported_message',(select to_jsonb(m) from private.messages m where m.id=cs.entity_id));
  elsif cs.entity_type='conversation' then
   result:=result||jsonb_build_object('conversation',(select to_jsonb(conv) from private.conversations conv where conv.id=cs.entity_id),
    'chat_evidence',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'sender_id',m.sender_id,'sender_name',(select display_name from private.profiles where id=m.sender_id),'body',m.body,'hidden',m.hidden,'created_at',m.created_at) order by m.created_at) from private.messages m where m.conversation_id=cs.entity_id),'[]'::jsonb));
  elsif cs.entity_type in ('booking','completion') then
   select * into b from private.bookings where id=cs.entity_id;
   result:=result||jsonb_build_object('booking',private.booking_json(b,u),
    'chat_evidence',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'sender_id',m.sender_id,'sender_name',(select display_name from private.profiles where id=m.sender_id),'body',m.body,'hidden',m.hidden,'created_at',m.created_at) order by m.created_at) from private.conversations conv join private.messages m on m.conversation_id=conv.id where conv.booking_id=b.id),'[]'::jsonb));
  elsif cs.entity_type='review' then result:=result||jsonb_build_object('review',(select to_jsonb(r) from private.reviews r where r.id=cs.entity_id));
  elsif cs.entity_type='payment' then result:=result||jsonb_build_object('payment',(select to_jsonb(a)-'checkout' from private.payment_attempts a where a.id=cs.entity_id)); end if;
  perform private.audit_event(u,'case.evidence_review','case',cs.id,jsonb_build_object('purpose',reason));
 when 'admin_restrictions' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('display_name',(select display_name from private.profiles where id=x.user_id))),'[]'::jsonb) into result from (select * from private.restrictions where not(data ? 'active') or active=(data->>'active')::boolean order by created_at desc limit lim offset off) x;
 when 'admin_payments' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'checkout'-'evidence_digest'),'[]'::jsonb) into result from (select * from private.payment_attempts where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_payment' then
  perform private.require_admin(); select to_jsonb(a)||jsonb_build_object('obligation',(select to_jsonb(o) from private.obligations o where o.id=a.obligation_id)) into result from private.payment_attempts a where a.id=target;
 when 'admin_policies' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.policy_versions order by revision desc limit lim offset off) x;
 when 'admin_audit' then
  perform private.require_admin();
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('actor_name',(select display_name from private.profiles where id=x.actor_id))),'[]'::jsonb) into result
  from (
   select * from private.audit a
   where (coalesce(data->>'action','')=''
    or a.action ilike '%'||left(data->>'action',100)||'%'
    or a.correlation_id::text ilike '%'||left(data->>'action',100)||'%'
    or coalesce(a.entity_id::text,'') ilike '%'||left(data->>'action',100)||'%'
    or exists(select 1 from private.profiles pr where pr.id=a.actor_id and pr.display_name ilike '%'||left(data->>'action',100)||'%'))
   and (not(data ? 'entity_id') or entity_id=(data->>'entity_id')::uuid)
   order by id desc limit lim offset off
  ) x;
 when 'admin_data_requests' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.data_requests order by created_at desc limit lim offset off) x;
 when 'admin_users' then
  perform private.require_admin(); select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'display_name',x.display_name,'city',x.city,'account_state',x.account_state,'consecutive_strikes',x.consecutive_strikes,'is_provider',exists(select 1 from private.provider_applications a where a.user_id=x.id and status='approved'))),'[]'::jsonb) into result
  from (select * from private.profiles where coalesce(data->>'name','')='' or display_name ilike '%'||left(data->>'name',80)||'%' order by created_at desc limit lim offset off) x;
 when 'admin_metrics' then
  perform private.require_admin();
  begins:=coalesce((data->>'starts_at')::timestamptz,now()-interval '30 days'); ends:=coalesce((data->>'ends_at')::timestamptz,now());
  if begins>=ends or ends-begins>interval '366 days' then raise exception 'INVALID_INTERVAL: Choose a reporting interval up to one year.'; end if;
  result:=jsonb_build_object('starts_at',begins,'ends_at',ends,
   'listings_by_type',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select r.service_type k,count(*) n from private.listings l join private.listing_revisions r on r.id=l.approved_revision_id group by r.service_type) x),
   'current_approved_listings_by_type',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select r.service_type k,count(*) n from private.listings l join private.listing_revisions r on r.id=l.approved_revision_id group by r.service_type) x),
   'new_listings_by_type',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select r.service_type k,count(*) n from private.listings l join private.listing_revisions r on r.id=l.approved_revision_id where l.created_at>=begins and l.created_at<ends group by r.service_type) x),
   'bookings_by_status',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select status k,count(*) n from private.bookings where created_at>=begins and created_at<ends group by status) x),
   'payments_by_status',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select status k,count(*) n from private.payment_attempts where created_at>=begins and created_at<ends group by status) x),
   'direct_payments_by_status',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select private.direct_payment_status(consumer_confirmed,provider_confirmed) k,count(*) n from private.obligations where purpose='service' and created_at>=begins and created_at<ends group by 1) x),
   'confirmed_direct_minor',(select coalesce(sum(amount_minor),0) from private.obligations where purpose='service' and consumer_confirmed is true and provider_confirmed is true and paid_at>=begins and paid_at<ends),
   'paid_service_minor',(select coalesce(sum(amount_minor),0) from private.obligations where purpose='service' and status='paid' and paid_at>=begins and paid_at<ends));
  perform private.audit_event(u,'metrics.export','report',null,jsonb_build_object('starts_at',begins,'ends_at',ends));
 else raise exception 'UNKNOWN_QUERY: Unsupported query.';
 end case;
 return coalesce(result,'null'::jsonb);
end $$;

create or replace function private.pnc_mutate(action text, data jsonb, request_id uuid) returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare u uuid:=private.require_user(); result jsonb; cached private.request_cache; payload_hash text;
 target uuid; a private.provider_applications; l private.listings; rev private.listing_revisions; v private.vehicles; r private.resources;
 q private.quotes; b private.bookings; p private.policy_versions; o private.obligations; attempt private.payment_attempts;
 restriction private.restrictions; appeal private.appeals; c private.conversations; cs private.cases; f private.files;
 begins timestamptz; ends timestamptz; note text; decision text; item jsonb; ids uuid[]; resource uuid; n integer; amount bigint; new_id uuid;
begin
 if request_id is null or jsonb_typeof(data)<>'object' or length(data::text)>65536 then raise exception 'INVALID_REQUEST: Invalid command.'; end if;
 perform set_config('pnc.correlation_id',coalesce(nullif(data->>'_correlation_id','')::uuid,request_id)::text,true);
 perform pg_advisory_xact_lock(hashtextextended(u::text,0));
 payload_hash:=encode(extensions.digest(action||data::text,'sha256'),'hex');
 select * into cached from private.request_cache where user_id=u and request_cache.request_id=pnc_mutate.request_id;
 if cached.user_id is not null then
  if cached.action<>action or cached.payload_hash<>payload_hash then raise exception 'IDEMPOTENCY_MISMATCH: The request identifier was already used for a different operation.'; end if;
  return cached.response;
 end if;
 perform private.rate_limit(u,'commands',60);
 if data ? 'id' then target:=(data->>'id')::uuid; end if;
 case action
 when 'set_payout_destination' then
  perform private.require_admin();target:=(data->>'provider_id')::uuid;perform private.require_provider(target);
  note:=private.check_text(data->>'reason',5,2000,'Destination verification reason');
  insert into private.provider_payout_destinations(provider_id,recipient_reference,approved_by,reason)
  values(target,private.check_text(data->>'recipient_reference',3,200,'Merchant recipient reference'),u,note)
  on conflict(provider_id) do update set recipient_reference=excluded.recipient_reference,approved_by=u,reason=note,approved_at=now();
  perform private.audit_event(u,'settlement.destination_approved','account',target,jsonb_build_object('reason',note));result:=jsonb_build_object('saved',true);
 when 'save_profile' then
  update private.profiles set display_name=private.check_text(data->>'display_name',2,80,'Display name'),city=private.check_text(coalesce(data->>'city','Lahore'),2,80,'City'),
   phone=case when coalesce(data->>'phone','')='' then null else private.check_text(data->>'phone',7,30,'Phone') end,updated_at=now() where id=u;
  result:=jsonb_build_object('id',u); perform private.audit_event(u,'profile.update','account',u);
 when 'save_preferences' then
  if coalesce(data->>'theme','system') not in ('light','dark','system') then raise exception 'INVALID_THEME: Choose light, dark or system.'; end if;
  update private.profiles set theme=coalesce(data->>'theme',theme),push_enabled=coalesce((data->>'push_enabled')::boolean,push_enabled),reminders_enabled=coalesce((data->>'reminders_enabled')::boolean,reminders_enabled),updated_at=now() where id=u;
  result:=jsonb_build_object('saved',true);
 when 'save_vehicle' then
  if target is null then
   insert into private.vehicles(user_id,label,category,electric,connector,registration) values(u,private.check_text(data->>'label',2,100,'Vehicle name'),data->>'category',coalesce((data->>'electric')::boolean,false),nullif(data->>'connector',''),nullif(data->>'registration','')) returning id into target;
  else
   update private.vehicles set label=private.check_text(data->>'label',2,100,'Vehicle name'),category=data->>'category',electric=coalesce((data->>'electric')::boolean,false),connector=nullif(data->>'connector',''),registration=nullif(data->>'registration','') where id=target and user_id=u and not archived;
   if not found then raise exception 'FORBIDDEN: This vehicle is not yours.' using errcode='42501'; end if;
  end if; result:=jsonb_build_object('id',target);
 when 'archive_vehicle' then
  if exists(select 1 from private.bookings where vehicle_id=target and consumer_id=u and status in ('pending','confirmed','checked_in','in_progress','completion_pending')) then raise exception 'ACTIVE_BOOKING: Keep this vehicle until its active bookings are resolved.'; end if;
  update private.vehicles set archived=true where id=target and user_id=u;
  if not found then raise exception 'FORBIDDEN: This vehicle is not yours.' using errcode='42501'; end if; result:=jsonb_build_object('id',target);
 when 'save_provider' then
  select * into a from private.provider_applications where user_id=u for update;
  if a.id is not null and a.status not in ('draft','changes_requested','rejected') then raise exception 'APPLICATION_LOCKED: This application cannot be edited in its current state.'; end if;
  note:=case when coalesce(data->>'phone','')='' then null else private.check_text(data->>'phone',7,30,'Phone number') end;
  if a.id is null then
   insert into private.provider_applications(user_id,legal_name,identity_number,phone,permission_description,liability_consent,liability_consent_at,liability_version)
   values(u,private.check_text(data->>'legal_name',2,120,'Legal name'),private.check_text(data->>'identity_number',5,80,'CNIC / Identity number'),note,private.check_text(data->>'permission_description',10,4000,'Area and ownership details'),coalesce((data->>'liability_consent')::boolean,false),case when coalesce((data->>'liability_consent')::boolean,false) then now() else null end,case when coalesce((data->>'liability_consent')::boolean,false) then coalesce(nullif(data->>'liability_version',''),'2026-11-26') else null end) returning id into target;
  else
   insert into private.provider_application_revisions(application_id,revision,snapshot) values(a.id,a.revision,to_jsonb(a)) on conflict(application_id,revision) do nothing;
   target:=a.id; update private.provider_applications set legal_name=private.check_text(data->>'legal_name',2,120,'Legal name'),identity_number=private.check_text(data->>'identity_number',5,80,'CNIC / Identity number'),phone=coalesce(note,phone),permission_description=private.check_text(data->>'permission_description',10,4000,'Area and ownership details'),liability_consent=coalesce((data->>'liability_consent')::boolean,liability_consent),liability_consent_at=case when coalesce((data->>'liability_consent')::boolean,false) then coalesce(liability_consent_at,now()) else null end,liability_version=case when coalesce((data->>'liability_consent')::boolean,false) then coalesce(nullif(data->>'liability_version',''),'2026-11-26') else null end,status='draft',revision=revision+1,updated_at=now() where id=target;
  end if;
  if note is not null then update private.profiles set phone=coalesce(nullif(phone,''),note),updated_at=now() where id=u; end if;
  result:=jsonb_build_object('id',target); perform private.audit_event(u,'provider.draft','provider',target);
 when 'submit_provider' then
  select * into a from private.provider_applications where id=target and user_id=u for update;
  if a.id is null or a.status not in ('draft','changes_requested','rejected') then raise exception 'APPLICATION_LOCKED: Save an editable provider application first.'; end if;
  if a.phone is null or length(trim(a.phone))<7 then raise exception 'PHONE_REQUIRED: Enter your contact phone number before submitting.'; end if;
  if not coalesce(a.liability_consent,false) then raise exception 'LIABILITY_CONSENT_REQUIRED: Accept the provider consent and liability form before submitting.'; end if;
  foreach note in array array['identity','resource','permission'] loop
   if not exists(select 1 from private.files where entity_type='provider' and entity_id=a.id and category=note and scan_status='clean' and removed_at is null and superseded_at is null) then raise exception 'EVIDENCE_REQUIRED: Upload your CNIC, site photo, and ownership or permission proof before submitting.'; end if;
  end loop;
  update private.provider_applications set status='pending',submitted_at=now(),updated_at=now() where id=a.id;
  perform private.audit_event(u,'provider.submitted','provider',a.id); result:=jsonb_build_object('id',a.id,'status','pending');
 when 'provider_decision' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Decision reason'); decision:=data->>'decision';
  if decision not in ('approved','rejected','changes_requested') then raise exception 'INVALID_DECISION: Choose approve, reject or request changes.'; end if;
  select * into a from private.provider_applications where id=target and status in ('pending','suspended') for update;
  if a.id is null then raise exception 'STALE_REVIEW: The application has already been reviewed.'; end if;
  if a.user_id=u then raise exception 'SELF_REVIEW_FORBIDDEN: Another administrator must review your application.' using errcode='42501'; end if;
  if decision='approved' then
   if exists(select 1 from unnest(array['identity','resource','permission']) req(cat) where not exists(select 1 from private.files where entity_type='provider' and entity_id=a.id and category=req.cat and scan_status='clean' and removed_at is null and superseded_at is null)) then
    raise exception 'EVIDENCE_REQUIRED: Current clean identity, site photo, and ownership or permission evidence are required before approval.';
   end if;
  end if;
  update private.provider_applications set status=decision,previous_status=null,feedback=note,reviewed_by=u,updated_at=now() where id=a.id;
  insert into private.provider_application_revisions(application_id,revision,snapshot) select x.id,x.revision,to_jsonb(x) from private.provider_applications x where x.id=a.id on conflict(application_id,revision) do nothing;
  if decision='approved' then update private.restrictions set active=false,cleared_by=u,cleared_at=now() where user_id=a.user_id and active and reason='provider_suspension'; end if;
  perform private.audit_event(u,'provider.'||decision,'provider',a.id,jsonb_build_object('reason',note,'revision',a.revision));
  perform private.notify(a.user_id,'verification','provider',a.id,'Provider application reviewed',replace(initcap(decision),'_',' ')||'. Open the application to read the feedback.');
  result:=jsonb_build_object('id',a.id,'status',decision);
 when 'save_resource' then
  perform private.require_provider(u);
  if not private.valid_opening(coalesce(data->'opening','[]'::jsonb)) then raise exception 'INVALID_SCHEDULE: Use valid weekday opening intervals.'; end if;
  if target is null then
   insert into private.resources(owner_id,label,kind,capacity,connector,power_kw,opening) values(u,private.check_text(data->>'label',2,100,'Resource label'),data->>'kind',coalesce((data->>'capacity')::integer,1),nullif(data->>'connector',''),(data->>'power_kw')::numeric,coalesce(data->'opening','[]'::jsonb)) returning id into target;
  else
   select * into r from private.resources where id=target and owner_id=u for update; if r.id is null then raise exception 'FORBIDDEN: This resource is not yours.' using errcode='42501'; end if;
   if exists(select 1 from private.claims cl join private.bookings b on b.id=cl.booking_id where cl.resource_id=r.id and cl.ends_at>now() and (b.status in ('confirmed','checked_in','in_progress','completion_pending') or (b.status='pending' and b.hold_enabled and b.expires_at>now()))) then raise exception 'ACTIVE_CLAIMS: Resolve reserved intervals before changing this resource.'; end if;
   update private.resources set label=private.check_text(data->>'label',2,100,'Resource label'),capacity=coalesce((data->>'capacity')::integer,capacity),connector=nullif(data->>'connector',''),power_kw=(data->>'power_kw')::numeric,opening=coalesce(data->'opening',opening) where id=r.id;
   update private.listings set active=false,approved_revision_id=null,updated_at=now() where owner_id=u and approved_revision_id in (select revision_id from private.listing_resources where resource_id=r.id);
   perform private.audit_event(u,'resource.material_change','resource',r.id,jsonb_build_object('requires_listing_review',true));
  end if; result:=jsonb_build_object('id',target);
 when 'save_availability' then
  perform private.require_provider(u); select * into r from private.resources where id=target and owner_id=u for update; if r.id is null then raise exception 'FORBIDDEN: This resource is not yours.' using errcode='42501'; end if;
  if not private.valid_opening(data->'opening') then raise exception 'INVALID_SCHEDULE: Use valid weekday opening intervals.'; end if;
  update private.resources set opening=data->'opening' where id=r.id;
  if exists(select 1 from private.claims cl join private.bookings b on b.id=cl.booking_id where cl.resource_id=r.id and cl.ends_at>now() and
    (b.status in ('confirmed','checked_in','in_progress','completion_pending') or (b.status='pending' and b.hold_enabled and b.expires_at>now())) and not private.resource_open(r.id,b.starts_at,b.ends_at)) then raise exception 'RESERVED_INTERVAL: Opening changes cannot invalidate an existing reservation.'; end if;
  perform private.audit_event(u,'resource.availability','resource',r.id); result:=jsonb_build_object('id',r.id);
 when 'add_blackout' then
  perform private.require_provider(u); select * into r from private.resources where id=(data->>'resource_id')::uuid and owner_id=u for update; if r.id is null then raise exception 'FORBIDDEN: This resource is not yours.' using errcode='42501'; end if;
  begins:=(data->>'starts_at')::timestamptz; ends:=(data->>'ends_at')::timestamptz;
  if begins>=ends or ends<=now() then raise exception 'INVALID_INTERVAL: Choose a valid future blackout.'; end if;
  if private.peak_occupancy(r.id,begins,ends)>0 then raise exception 'RESERVED_INTERVAL: A blackout cannot invalidate a reservation.'; end if;
  insert into private.blackouts(resource_id,starts_at,ends_at,reason) values(r.id,begins,ends,private.check_text(data->>'reason',3,500,'Blackout reason')) returning id into target; result:=jsonb_build_object('id',target);
 when 'remove_blackout' then
  perform private.require_provider(u); delete from private.blackouts k using private.resources r where k.id=target and r.id=k.resource_id and r.owner_id=u;
  if not found then raise exception 'FORBIDDEN: This blackout is not yours.' using errcode='42501'; end if; result:=jsonb_build_object('id',target);
 when 'save_listing' then
  perform private.require_provider(u);
  if target is null then insert into private.listings(owner_id) values(u) returning * into l;
  else select * into l from private.listings where id=target and owner_id=u and not archived for update; end if;
  if l.id is null then raise exception 'FORBIDDEN: This listing is not yours.' using errcode='42501'; end if;
  if (data->>'latitude')::numeric not between -90 and 90 or (data->>'longitude')::numeric not between -180 and 180 then raise exception 'INVALID_LOCATION: Choose valid coordinates.'; end if;
  ids:=array(select value::text::uuid from jsonb_array_elements_text(data->'resource_ids'));
  if cardinality(ids) not between 1 and 2 or exists(select 1 from unnest(ids) x where not exists(select 1 from private.resources where id=x and owner_id=u and active)) then raise exception 'RESOURCE_REQUIRED: Select your own active physical units.'; end if;
  if data->>'service_type'='combined' then
   if (select count(distinct kind) from private.resources where id=any(ids))<>2 then raise exception 'COMBINED_RESOURCES_REQUIRED: Select a parking unit and a charging unit.'; end if;
  elsif cardinality(ids)<>1 or not exists(select 1 from private.resources where id=ids[1] and kind=data->>'service_type') then raise exception 'RESOURCE_TYPE_MISMATCH: Select the matching physical resource.'; end if;
  insert into private.listing_revisions(listing_id,version,title,description,service_type,address,location,vehicle_types,access_instructions,rate_minor,unit_minutes)
  values(l.id,coalesce((select max(version)+1 from private.listing_revisions where listing_id=l.id),1),private.check_text(data->>'title',3,100,'Title'),private.check_text(data->>'description',10,4000,'Description'),data->>'service_type',private.check_text(data->>'address',5,500,'Address'),
   extensions.st_setsrid(extensions.st_makepoint((data->>'longitude')::double precision,(data->>'latitude')::double precision),4326)::extensions.geography,
   array(select jsonb_array_elements_text(data->'vehicle_types')),coalesce(data->>'access_instructions',''),(data->>'rate_minor')::bigint,(data->>'unit_minutes')::integer) returning * into rev;
  insert into private.listing_resources(revision_id,resource_id) select rev.id,unnest(ids);
  update private.listings set updated_at=now() where id=l.id;
  perform private.audit_event(u,'listing.draft','listing',rev.id,jsonb_build_object('listing_id',l.id,'version',rev.version));
  result:=jsonb_build_object('id',l.id,'revision_id',rev.id,'version',rev.version);
 when 'submit_listing' then
  perform private.require_provider(u); select r.* into rev from private.listing_revisions r join private.listings l on l.id=r.listing_id where r.id=target and l.owner_id=u and not l.archived and r.status in ('draft','changes_requested','rejected') for update of r;
  if rev.id is null then raise exception 'LISTING_LOCKED: Save an editable listing revision first.'; end if;
  if not exists(select 1 from private.files where entity_type='listing' and entity_id=rev.id and category='photo' and scan_status='clean' and removed_at is null and superseded_at is null) then raise exception 'PHOTO_REQUIRED: Upload a current resource photo.'; end if;
  update private.listing_revisions set status='pending' where id=rev.id;
  perform private.audit_event(u,'listing.submitted','listing',rev.id); result:=jsonb_build_object('id',rev.id,'status','pending');
 when 'listing_decision' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Decision reason'); decision:=data->>'decision';
  if decision not in ('approved','rejected','changes_requested') then raise exception 'INVALID_DECISION: Choose approve, reject or request changes.'; end if;
  select * into rev from private.listing_revisions where id=target and status='pending' for update; if rev.id is null then raise exception 'STALE_REVIEW: The revision has already been reviewed.'; end if;
  select * into l from private.listings where id=rev.listing_id for update;
  if l.owner_id=u then raise exception 'SELF_REVIEW_FORBIDDEN: Another administrator must review your listing.' using errcode='42501'; end if;
  if decision='approved' then
   perform private.require_provider(l.owner_id);
   if (l.approved_revision_id is not null and rev.version <= coalesce((select version from private.listing_revisions where id=l.approved_revision_id),0))
      or exists(select 1 from private.listing_revisions newer where newer.listing_id=l.id and newer.version>rev.version and newer.status in ('pending','approved')) then
    raise exception 'STALE_REVISION: A newer listing revision exists and must be reviewed instead.';
   end if;
  end if;
  update private.listing_revisions set status=decision,feedback=note,reviewed_by=u where id=rev.id;
  if decision='approved' then update private.listings set approved_revision_id=rev.id,active=(not archived and not paused_by_owner),updated_at=now() where id=l.id; end if;
  perform private.audit_event(u,'listing.'||decision,'listing',rev.id,jsonb_build_object('reason',note,'listing_id',l.id,'version',rev.version));
  perform private.notify(l.owner_id,'verification','listing',l.id,'Listing reviewed',replace(initcap(decision),'_',' ')||'. Open the listing for the reviewer feedback.'); result:=jsonb_build_object('id',rev.id,'status',decision);
 when 'listing_visibility' then
  perform private.require_provider(u); select * into l from private.listings where id=target and owner_id=u for update; if l.id is null then raise exception 'FORBIDDEN: This listing is not yours.' using errcode='42501'; end if;
  if coalesce((data->>'active')::boolean,false) and (l.archived or l.approved_revision_id is null) then raise exception 'LISTING_NOT_APPROVED: Only an approved, unarchived listing can be published.'; end if;
  update private.listings set active=coalesce((data->>'active')::boolean,false),paused_by_owner=case when coalesce((data->>'archive')::boolean,false) then paused_by_owner else not coalesce((data->>'active')::boolean,false) end,archived=archived or coalesce((data->>'archive')::boolean,false),updated_at=now() where id=l.id;
  perform private.audit_event(u,'listing.visibility','listing',l.id,data-'id'); result:=jsonb_build_object('id',l.id);
 when 'favourite' then
  if not exists(select 1 from private.listings where id=target and approved_revision_id is not null) then raise exception 'LISTING_NOT_FOUND: This listing is unavailable.'; end if;
  if coalesce((data->>'saved')::boolean,true) then insert into private.favourites(user_id,listing_id) values(u,target) on conflict do nothing;
  else delete from private.favourites where user_id=u and listing_id=target; end if; result:=jsonb_build_object('id',target,'saved',coalesce((data->>'saved')::boolean,true));
 when 'quote' then
  perform private.require_new_activity(u); select * into l from private.listings where id=(data->>'listing_id')::uuid;
  if l.id is null or l.owner_id=u then raise exception 'INVALID_LISTING: Select an available listing from another provider.'; end if;
  select * into rev from private.listing_revisions where id=l.approved_revision_id;
  select * into v from private.vehicles where id=(data->>'vehicle_id')::uuid and user_id=u;
  begins:=(data->>'starts_at')::timestamptz; ends:=(data->>'ends_at')::timestamptz; p:=private.current_policy();
  if p.unpaid_blocks_new and exists(select 1 from private.obligations where consumer_id=u and purpose='service' and status='due') then raise exception 'UNPAID_SERVICE: Pay outstanding completed services before making a new booking.'; end if;
  perform private.validate_interval(l,rev,v,begins,ends);
  amount:=ceil(extract(epoch from(ends-begins))/60/rev.unit_minutes)::bigint*rev.rate_minor;
  insert into private.quotes(consumer_id,listing_id,revision_id,vehicle_id,starts_at,ends_at,amount_minor,policy_id,snapshot,expires_at)
  values(u,l.id,rev.id,v.id,begins,ends,amount,p.id,jsonb_build_object('listing',private.listing_json(l),'vehicle',to_jsonb(v)-'registration','access_instructions',rev.access_instructions,
   'policy',jsonb_build_object('id',p.id,'revision',p.revision,'fee_basis_points',p.fee_basis_points,'cancellation_fine_minor',p.cancellation_fine_minor,'hold_minutes',p.hold_minutes,'holds_enabled',p.holds_enabled,'reminder_minutes',p.reminder_minutes,'turnaround_minutes',p.turnaround_minutes,'emergency_exemptions',p.emergency_exemptions)),least(now()+interval '2 minutes',begins)) returning * into q;
  result:=to_jsonb(q);
 when 'request_booking' then
  perform private.require_new_activity(u); select * into q from private.quotes where id=(data->>'quote_id')::uuid and consumer_id=u for update;
  if q.id is null or q.consumed or q.expires_at<=now() then raise exception 'QUOTE_EXPIRED: Refresh the quote before booking.'; end if;
  select * into l from private.listings where id=q.listing_id for update; select * into rev from private.listing_revisions where id=q.revision_id;
  if l.approved_revision_id<>q.revision_id then raise exception 'LISTING_CHANGED: Review the latest listing details and quote.'; end if;
  select * into v from private.vehicles where id=q.vehicle_id and user_id=u; select * into p from private.policy_versions where id=q.policy_id;
  perform 1 from private.resources where id in (select resource_id from private.listing_resources where revision_id=rev.id) order by id for update;
  if p.unpaid_blocks_new and exists(select 1 from private.obligations where consumer_id=u and purpose='service' and status='due') then raise exception 'UNPAID_SERVICE: Pay outstanding completed services before making a new booking.'; end if;
  perform private.validate_interval(l,rev,v,q.starts_at,q.ends_at,null,q.policy_id);
  insert into private.bookings(quote_id,consumer_id,provider_id,listing_id,revision_id,vehicle_id,starts_at,ends_at,expires_at,hold_enabled,amount_minor,policy_id,snapshot)
  values(q.id,u,l.owner_id,l.id,rev.id,v.id,q.starts_at,q.ends_at,least(now()+(p.hold_minutes*interval '1 minute'),q.starts_at),p.holds_enabled,q.amount_minor,p.id,q.snapshot) returning * into b;
  insert into private.claims(booking_id,resource_id,quantity,starts_at,ends_at) select b.id,resource_id,quantity,b.starts_at,b.ends_at+(p.turnaround_minutes*interval '1 minute') from private.listing_resources where revision_id=rev.id;
  update private.quotes set consumed=true where id=q.id; perform private.booking_event(b,u,'requested'); result:=private.booking_json(b,u);
 when 'approve_booking','decline_booking','cancel_booking','check_in','start_service','end_service','confirm_completion','dispute_completion','resolve_completion' then
  select * into b from private.bookings where id=target for update;
  if b.id is null then raise exception 'BOOKING_NOT_FOUND: The booking is unavailable.'; end if;
  if action='resolve_completion' then perform private.require_admin();
  elsif u<>b.consumer_id and u<>b.provider_id then raise exception 'FORBIDDEN: This booking is not yours.' using errcode='42501'; end if;
  select * into p from private.policy_versions where id=b.policy_id;
  case action
  when 'approve_booking' then
   if u<>b.provider_id then raise exception 'FORBIDDEN: Only the provider can approve.' using errcode='42501'; end if;
   perform private.require_provider(u); perform private.require_new_activity(b.consumer_id);
   if b.status<>'pending' or b.expires_at<=now() then raise exception 'REQUEST_EXPIRED: This request can no longer be approved.'; end if;
   select * into l from private.listings where id=b.listing_id; select * into rev from private.listing_revisions where id=b.revision_id; select * into v from private.vehicles where id=b.vehicle_id;
   perform 1 from private.resources where id in(select resource_id from private.claims where booking_id=b.id) order by id for update;
   perform private.validate_interval(l,rev,v,b.starts_at,b.ends_at,b.id,b.policy_id);
   update private.bookings set status='confirmed',updated_at=now() where id=b.id returning * into b;
   insert into private.reminders(booking_id,due_at) values(b.id,greatest(now(),b.starts_at-(p.reminder_minutes*interval '1 minute'))) on conflict(booking_id) do nothing;
  when 'decline_booking' then
   if u<>b.provider_id or b.status<>'pending' then raise exception 'INVALID_TRANSITION: Only the provider can decline a pending request.'; end if;
   note:=private.check_text(data->>'reason',3,500,'Decline reason'); update private.bookings set status='declined',cancellation_reason=note,updated_at=now() where id=b.id returning * into b;
  when 'cancel_booking' then
   if b.status not in ('pending','confirmed') then raise exception 'INVALID_TRANSITION: Only a pending or confirmed reservation can be cancelled.'; end if;
   note:=private.check_text(data->>'reason',3,500,'Cancellation reason');
   if u=b.consumer_id and b.status='confirmed' then
    perform pg_advisory_xact_lock(hashtextextended(b.consumer_id::text,0));
    update private.profiles set consecutive_strikes=least(3,consecutive_strikes+1),updated_at=now() where id=b.consumer_id returning consecutive_strikes into n;
    b.strike_applied:=true;
    if n=3 then
     insert into private.restrictions(user_id,reason,explanation,policy_id) values(u,'cancellation','Three consecutive qualifying consumer cancellations.',p.id)
     on conflict(user_id) where active and reason='cancellation' do nothing returning * into restriction;
     if restriction.id is not null then
      if p.cancellation_fine_minor is not null then insert into private.obligations(consumer_id,restriction_id,purpose,amount_minor,fee_basis_points,payment_mode) values(u,restriction.id,'fine',p.cancellation_fine_minor,0,'gateway'); end if;
      perform private.notify(u,'restriction','restriction',restriction.id,'New bookings restricted','Pay the configured fine or submit an appeal for administrator review.');
      perform private.audit_event(u,'restriction.created','restriction',restriction.id);
     end if;
    end if;
   end if;
   update private.bookings set status='cancelled',cancellation_actor=u,cancellation_reason=note,strike_applied=b.strike_applied,updated_at=now() where id=b.id returning * into b;
   delete from private.reminders where booking_id=b.id;
  when 'check_in' then
   if u<>b.consumer_id or b.status<>'confirmed' or now()<b.starts_at-interval '30 minutes' or now()>b.ends_at then raise exception 'INVALID_TRANSITION: Check in during your confirmed arrival window.'; end if;
   update private.bookings set status='checked_in',check_in_at=now(),updated_at=now() where id=b.id returning * into b;
  when 'start_service' then
   if u<>b.provider_id or b.status<>'checked_in' then raise exception 'INVALID_TRANSITION: The provider starts a checked-in service.'; end if;
   update private.bookings set status='in_progress',service_start_at=now(),updated_at=now() where id=b.id returning * into b;
  when 'end_service' then
   if u<>b.provider_id or b.status<>'in_progress' then raise exception 'INVALID_TRANSITION: The provider ends an active service.'; end if;
   update private.bookings set status='completion_pending',service_end_at=now(),updated_at=now() where id=b.id returning * into b;
  when 'dispute_completion' then
   if u<>b.consumer_id or b.status<>'completion_pending' then raise exception 'INVALID_TRANSITION: Only the consumer can dispute pending completion.'; end if;
   note:=private.check_text(data->>'reason',10,4000,'Dispute reason');
   perform pg_advisory_xact_lock(hashtextextended('pnc:retention_purge',0));
   insert into private.cases(reporter_id,entity_type,entity_id,category,explanation) values(u,'completion',b.id,'Completion dispute',note) returning id into new_id;
   update private.files set purge_claimed_at=null where purge_claimed_at is not null and removed_at is null and private.retention_held('file',id);
   perform private.audit_event(u,'completion.disputed','case',new_id,jsonb_build_object('booking_id',b.id));
   perform private.booking_event(b,u,'completion_disputed',note);
   result:=jsonb_build_object('id',new_id,'booking_id',b.id);
  when 'confirm_completion','resolve_completion' then
   if action='confirm_completion' then
    if b.status<>'completion_pending' then raise exception 'INVALID_TRANSITION: Completion must first be reported by the provider.'; end if;
    if u<>b.consumer_id then raise exception 'FORBIDDEN: The consumer confirms completion.' using errcode='42501'; end if;
    if exists(select 1 from private.cases where entity_type='completion' and entity_id=b.id and status in ('open','investigating')) then raise exception 'DISPUTE_OPEN: The administrator must resolve the completion dispute.'; end if;
   else
    if b.status not in ('completion_pending','in_progress','checked_in') then raise exception 'INVALID_TRANSITION: Booking cannot be administratively completed in its current state.'; end if;
    note:=private.check_text(data->>'reason',10,2000,'Resolution reason');
    if not exists(select 1 from private.cases where entity_type in ('completion','booking') and entity_id=b.id and status in ('open','investigating')) then raise exception 'CASE_REQUIRED: Administrative completion needs an open completion or booking case.'; end if;
    update private.cases set status='resolved',resolution=note,resolved_at=now(),assigned_to=u where entity_type in ('completion','booking') and entity_id=b.id and status in ('open','investigating');
   end if;
   update private.bookings set status='completed',service_end_at=coalesce(service_end_at,now()),completed_at=now(),updated_at=now() where id=b.id returning * into b;
   -- Preserve configured turnaround buffer on shared resources through completion (#59).
   update private.claims set ends_at=greatest(ends_at,now()+(p.turnaround_minutes*interval '1 minute')) where booking_id=b.id;
   insert into private.obligations(consumer_id,provider_id,booking_id,purpose,amount_minor,fee_basis_points,payment_mode)
   values(b.consumer_id,b.provider_id,b.id,'service',b.amount_minor,0,'direct') on conflict(booking_id) do nothing;
   update private.profiles set consecutive_strikes=0,strike_reset_at=now(),updated_at=now() where id=b.consumer_id;
   delete from private.reminders where booking_id=b.id;
  end case;
  if action<>'dispute_completion' then perform private.booking_event(b,u,action,note); result:=private.booking_json(b,u); end if;
 when 'confirm_direct_payment' then
  if data ? 'booking_id' then
   select * into b from private.bookings where id=(data->>'booking_id')::uuid for update;
  elsif data ? 'obligation_id' then
   select b2.* into b from private.obligations o2 join private.bookings b2 on b2.id=o2.booking_id where o2.id=(data->>'obligation_id')::uuid for update of b2;
  else
   raise exception 'INVALID_REQUEST: Specify booking_id or obligation_id.';
  end if;
  if b.id is null or b.status<>'completed' then raise exception 'BOOKING_NOT_COMPLETED: Direct payment can only be confirmed after service completion.'; end if;
  if u<>b.consumer_id and u<>b.provider_id then raise exception 'FORBIDDEN: Only a booking participant can confirm direct payment.' using errcode='42501'; end if;
  if not (data ? 'confirmed') or jsonb_typeof(data->'confirmed')<>'boolean' then raise exception 'INVALID_INPUT: Provide confirmed as true or false.'; end if;
  decision:=case when (data->>'confirmed')::boolean then 'yes' else 'no' end;
  note:=case when coalesce(trim(data->>'note'),'')='' then null else left(trim(data->>'note'),200) end;
  insert into private.obligations(consumer_id,provider_id,booking_id,purpose,amount_minor,fee_basis_points,payment_mode)
  values(b.consumer_id,b.provider_id,b.id,'service',b.amount_minor,0,'direct') on conflict(booking_id) do nothing;
  select * into o from private.obligations where booking_id=b.id for update;
  if o.payment_mode='gateway' then
   raise exception 'HISTORICAL_GATEWAY_PAYMENT: Historical gateway-settled obligations are read-only and cannot be changed through direct payment confirmation.';
  end if;
  if u=b.consumer_id then
   update private.obligations set consumer_confirmed=(data->>'confirmed')::boolean,consumer_confirmed_at=now(),consumer_confirmed_by=u,consumer_payment_note=coalesce(note,consumer_payment_note) where id=o.id returning * into o;
  else
   update private.obligations set provider_confirmed=(data->>'confirmed')::boolean,provider_confirmed_at=now(),provider_confirmed_by=u,provider_payment_note=coalesce(note,provider_payment_note) where id=o.id returning * into o;
  end if;
  if o.consumer_confirmed is true and o.provider_confirmed is true then
   update private.obligations set status='paid',paid_at=coalesce(paid_at,now()) where id=o.id returning * into o;
  elsif o.status='paid' then
   update private.obligations set status='due',paid_at=null where id=o.id returning * into o;
  end if;
  insert into private.booking_events(booking_id,actor_id,event,reason)
  values(b.id,u,case when u=b.consumer_id then 'payment_consumer_'||decision else 'payment_provider_'||decision end,
   coalesce(note,private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)));
  perform private.audit_event(u,'payment.direct_confirmation','obligation',o.id,jsonb_build_object(
   'booking_id',b.id,'role',case when u=b.consumer_id then 'consumer' else 'provider' end,'confirmed',(data->>'confirmed')::boolean,
   'confirmation_status',private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)));
  if private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)='confirmed_by_both' then
   perform private.notify(case when u=b.consumer_id then b.provider_id else b.consumer_id end,'payment','booking',b.id,'Payment confirmed by both','Both participants have confirmed direct payment for this completed booking.');
  elsif private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed)='disagreement' then
   perform private.notify(case when u=b.consumer_id then b.provider_id else b.consumer_id end,'payment','booking',b.id,'Payment reports disagree','The consumer and provider payment responses do not match. Open the booking to review or report an issue.');
  else
   perform private.notify(case when u=b.consumer_id then b.provider_id else b.consumer_id end,'payment','booking',b.id,'Payment confirmation update',case when u=b.consumer_id then 'The consumer updated their direct payment response. Confirm whether you received payment.' else 'The provider updated their receipt response. Confirm whether you paid directly.' end);
  end if;
  result:=(case when u=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end)||jsonb_build_object('confirmation_status',private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed),'booking_id',b.id);
 when 'resolve_payment_confirmation_case' then
  perform private.require_admin();
  decision:=data->>'outcome';
  if decision not in ('paid_verified','unpaid') then raise exception 'INVALID_DECISION: Choose paid_verified or unpaid.'; end if;
  note:=private.check_text(data->>'reason',5,2000,'Resolution reason');
  select * into o from private.obligations where id=coalesce((data->>'obligation_id')::uuid,target) and purpose='service' and payment_mode='direct' for update;
  if o.id is null then raise exception 'OBLIGATION_NOT_FOUND: Direct-payment obligation not found.'; end if;
  -- Preserve participant answers untouched; record separate administrative case outcome.
  update private.obligations
  set admin_resolution=decision,admin_resolution_reason=note,admin_resolved_by=u,admin_resolved_at=now()
  where id=o.id returning * into o;
  for cs in select * from private.cases where entity_type in ('booking','payment') and entity_id in (o.booking_id, o.id) and status in ('open','investigating') for update loop
   update private.cases set status='resolved',assigned_to=u,resolution=note,resolved_at=now() where id=cs.id;
   insert into private.case_events(case_id,actor_id,action,note) values(cs.id,u,'resolved','Payment confirmation case outcome: '||decision||' · '||note);
  end loop;
  perform private.audit_event(u,'payment.case_outcome_recorded','obligation',o.id,jsonb_build_object(
   'booking_id',o.booking_id,'outcome',decision,'reason',note,
   'consumer_confirmed',o.consumer_confirmed,'provider_confirmed',o.provider_confirmed));
  perform private.notify(o.consumer_id,'payment','booking',o.booking_id,'Payment case reviewed','An administrator recorded a separate case outcome for this booking.');
  perform private.notify(o.provider_id,'payment','booking',o.booking_id,'Payment case reviewed','An administrator recorded a separate case outcome for this booking.');
  result:=to_jsonb(o)||jsonb_build_object('confirmation_status',private.direct_payment_status(o.consumer_confirmed,o.provider_confirmed));
 when 'submit_appeal' then
  select * into restriction from private.restrictions where id=(data->>'restriction_id')::uuid and user_id=u and active and reason='cancellation' for update;
  if restriction.id is null then raise exception 'RESTRICTION_NOT_FOUND: There is no active cancellation restriction to appeal.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('pnc:retention_purge',0));
  insert into private.appeals(user_id,restriction_id,explanation) values(u,restriction.id,private.check_text(data->>'explanation',10,4000,'Appeal explanation')) returning * into appeal;
  update private.files set purge_claimed_at=null where purge_claimed_at is not null and removed_at is null and private.retention_held('file',id);
  perform private.audit_event(u,'appeal.submitted','appeal',appeal.id); result:=to_jsonb(appeal);
 when 'appeal_decision' then
  perform private.require_admin(); decision:=data->>'decision'; note:=private.check_text(data->>'reason',5,2000,'Decision reason');
  if decision not in ('approved','rejected') then raise exception 'INVALID_DECISION: Choose approve or reject.'; end if;
  select * into appeal from private.appeals where id=target and status='pending'; if appeal.id is null then raise exception 'STALE_REVIEW: This appeal has already been reviewed.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(appeal.user_id::text,0));
  select * into appeal from private.appeals where id=target and status='pending' for update; if appeal.id is null then raise exception 'STALE_REVIEW: This appeal has already been reviewed.'; end if;
  select * into restriction from private.restrictions where id=appeal.restriction_id for update;
  update private.appeals set status=decision,decision_reason=note,reviewed_by=u,reviewed_at=now() where id=appeal.id;
  if decision='approved' then
   update private.restrictions set active=false,cleared_by=u,cleared_at=now() where id=restriction.id;
   update private.obligations set status='waived' where restriction_id=restriction.id and status='due';
   if restriction.active then update private.profiles set consecutive_strikes=0,strike_reset_at=now() where id=appeal.user_id; end if;
   perform private.restore_due_fine_restriction(appeal.user_id);
  end if;
  perform private.audit_event(u,'appeal.'||decision,'appeal',appeal.id,jsonb_build_object('reason',note));
  perform private.notify(appeal.user_id,'appeal','restriction',restriction.id,'Appeal reviewed',initcap(decision)||'. Open the restriction for details.'); result:=jsonb_build_object('id',appeal.id,'status',decision);
 when 'start_payment' then
  select * into o from private.obligations where id=(data->>'obligation_id')::uuid and consumer_id=u for update;
  if o.id is null or o.status<>'due' then raise exception 'PAYMENT_NOT_DUE: This obligation does not permit a new payment.'; end if;
  if o.purpose='service' then raise exception 'DIRECT_PAYMENT_ONLY: Pay the provider directly after service completion and submit your payment confirmation in the app.'; end if;
  if exists(select 1 from private.payment_attempts where obligation_id=o.id and status='paid' and duplicate_charge) then raise exception 'PAYMENT_REVIEW_REQUIRED: A verified excess charge must be resolved before another payment.'; end if;
  select * into attempt from private.payment_attempts where obligation_id=o.id and status in ('initiated','pending','unknown') order by created_at desc limit 1;
  if attempt.id is not null then result:=to_jsonb(attempt)||jsonb_build_object('reused',true);
  else
   new_id:=gen_random_uuid(); insert into private.payment_attempts(id,obligation_id,consumer_id,provider,reference,amount_minor,environment)
   values(new_id,o.id,u,data->>'provider','T'||left(replace(new_id::text,'-',''),19),o.amount_minor,(select environment from private.runtime_config where id)) returning * into attempt;
   result:=to_jsonb(attempt)||jsonb_build_object('reused',false); perform private.audit_event(u,'payment.initiated','payment',attempt.id,jsonb_build_object('provider',attempt.provider,'environment',attempt.environment));
  end if;
 when 'request_refund' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Refund reason');
  select * into attempt from private.payment_attempts where id=target and status='paid';
  if attempt.id is null then raise exception 'REFUND_NOT_ELIGIBLE: Only a verified payment can be refunded.'; end if;
  if attempt.refund_reference is null then
   update private.payment_attempts set refund_reference='R'||left(replace(gen_random_uuid()::text,'-',''),19),refund_state='requested' where id=attempt.id;
   insert into private.cases(reporter_id,entity_type,entity_id,category,explanation,assigned_to,status)
   values(attempt.consumer_id,'payment',attempt.id,'Refund request',note,u,'investigating') returning id into new_id;
   perform private.audit_event(u,'payment.refund_requested','payment',attempt.id,jsonb_build_object('case_id',new_id,'reason',note));
  end if; result:=jsonb_build_object('id',attempt.id,'refund_requested',true);
 when 'submit_review' then
  select * into b from private.bookings where id=(data->>'booking_id')::uuid and consumer_id=u and status='completed';
  if b.id is null then raise exception 'REVIEW_NOT_ELIGIBLE: Review your own completed booking.'; end if;
  insert into private.reviews(booking_id,consumer_id,provider_id,rating,body) values(b.id,u,b.provider_id,(data->>'rating')::integer,private.check_text(data->>'body',3,2000,'Review')) returning id into target;
  perform private.audit_event(u,'review.created','review',target); result:=jsonb_build_object('id',target);
 when 'conversation' then
  if data ? 'booking_id' then
   select * into b from private.bookings where id=(data->>'booking_id')::uuid and (consumer_id=u or provider_id=u); if b.id is null then raise exception 'FORBIDDEN: This booking is not yours.' using errcode='42501'; end if;
   if b.status='pending' then raise exception 'CHAT_NOT_ACTIVE: Booking chat opens after provider approval.' using errcode='42501'; end if;
   if not private.booking_chat_active(b.status) then raise exception 'CHAT_CLOSED: This booking chat is closed. Report an issue from booking history if needed.' using errcode='42501'; end if;
   insert into private.conversations(consumer_id,provider_id,listing_id,booking_id) values(b.consumer_id,b.provider_id,b.listing_id,b.id) on conflict(booking_id) do update set booking_id=excluded.booking_id returning * into c;
  else
   select * into l from private.listings where id=(data->>'listing_id')::uuid and private.listing_eligible(listings); if l.id is null or l.owner_id=u then raise exception 'LISTING_UNAVAILABLE: Select another provider.'; end if;
   select * into c from private.conversations where consumer_id=u and provider_id=l.owner_id and listing_id=l.id and booking_id is null limit 1;
   if c.id is null then insert into private.conversations(consumer_id,provider_id,listing_id) values(u,l.owner_id,l.id) returning * into c; end if;
  end if; result:=to_jsonb(c);
 when 'send_message' then
  perform private.rate_limit(u,'chat',30); select * into c from private.conversations where id=(data->>'conversation_id')::uuid and (consumer_id=u or provider_id=u);
  if c.id is null then raise exception 'FORBIDDEN: This conversation is private.' using errcode='42501'; end if;
  if not private.conversation_accessible(c) then raise exception 'CHAT_CLOSED: This booking chat is closed. Report an issue from booking history if needed.' using errcode='42501'; end if;
  if exists(select 1 from private.restrictions where user_id=u and active and reason='suspension') then raise exception 'CHAT_RESTRICTED: Messaging is suspended on this account.'; end if;
  note:=private.check_text(data->>'body',1,4000,'Message'); if private.message_blocked(note) then raise exception 'CONTACT_SHARING_BLOCKED: Keep contact details and payment arrangements inside Park N Charge.'; end if;
  insert into private.messages(conversation_id,sender_id,body) values(c.id,u,note) returning id into target;
  perform private.notify(case when u=c.consumer_id then c.provider_id else c.consumer_id end,'message','conversation',c.id,'New message','You received a message in Park N Charge.');
  result:=jsonb_build_object('id',target,'body',note,'sender_id',u,'created_at',now(),'delivery_state','sent');
 when 'mark_notification' then update public.pnc_events set read_at=now() where id=target and user_id=u; if not found then raise exception 'FORBIDDEN: This notification is not yours.' using errcode='42501'; end if; result:=jsonb_build_object('id',target);
 when 'register_device' then
  note:=private.check_text(data->>'token',10,4096,'Device token'); insert into private.device_tokens(token,user_id) values(note,u) on conflict(token) do update set user_id=excluded.user_id,updated_at=now(); result:=jsonb_build_object('registered',true);
 when 'remove_device' then delete from private.device_tokens where token=data->>'token' and user_id=u; result:=jsonb_build_object('removed',true);
 when 'report' then
  decision:=data->>'entity_type'; target:=(data->>'entity_id')::uuid;
  case decision
  when 'listing' then if not exists(select 1 from private.listings where id=target and approved_revision_id is not null) then raise exception 'ENTITY_NOT_FOUND: This listing is unavailable.'; end if;
  when 'booking','completion' then if not exists(select 1 from private.bookings where id=target and (consumer_id=u or provider_id=u)) then raise exception 'FORBIDDEN: This booking is not yours.' using errcode='42501'; end if;
  when 'review' then if not exists(select 1 from private.reviews where id=target and (published or consumer_id=u or provider_id=u)) then raise exception 'ENTITY_NOT_FOUND: This review is unavailable.'; end if;
  when 'message' then if not exists(select 1 from private.messages m join private.conversations c on c.id=m.conversation_id where m.id=target and (c.consumer_id=u or c.provider_id=u)) then raise exception 'FORBIDDEN: This message is private.' using errcode='42501'; end if;
  when 'conversation' then if not exists(select 1 from private.conversations where id=target and (consumer_id=u or provider_id=u)) then raise exception 'FORBIDDEN: This conversation is private.' using errcode='42501'; end if;
  when 'payment' then if not exists(select 1 from private.payment_attempts where id=target and consumer_id=u) and not exists(select 1 from private.obligations where id=target and (consumer_id=u or provider_id=u)) then raise exception 'FORBIDDEN: This payment is not yours.' using errcode='42501'; end if;
  when 'account' then if target<>u then raise exception 'FORBIDDEN: Submit your own account issue.' using errcode='42501'; end if;
  else raise exception 'INVALID_ENTITY: Choose a supported report type.'; end case;
  perform pg_advisory_xact_lock(hashtextextended('pnc:retention_purge',0));
  insert into private.cases(reporter_id,entity_type,entity_id,category,explanation) values(u,decision,target,private.check_text(data->>'category',2,80,'Category'),private.check_text(data->>'explanation',10,4000,'Report explanation')) returning * into cs;
  update private.files set purge_claimed_at=null where purge_claimed_at is not null and removed_at is null and private.retention_held('file',id);
  insert into private.case_events(case_id,actor_id,action,note) values(cs.id,u,'submitted','Report submitted.'); perform private.audit_event(u,'case.created','case',cs.id); result:=to_jsonb(cs);
 when 'case_decision' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Case reason'); decision:=data->>'status';
  if decision not in ('investigating','resolved','dismissed') then raise exception 'INVALID_DECISION: Choose investigating, resolved or dismissed.'; end if;
  select * into cs from private.cases where id=target for update; if cs.id is null then raise exception 'CASE_NOT_FOUND: This case is unavailable.'; end if;
  if cs.entity_type='completion' and decision in ('resolved','dismissed') then
   select * into b from private.bookings where id=cs.entity_id for update;
   if b.id is not null and b.status='completion_pending' then
    if coalesce(data->>'booking_disposition','') not in ('complete','cancel') then
     raise exception 'BOOKING_DISPOSITION_REQUIRED: Specify booking_disposition ("complete" or "cancel") when closing an active completion dispute.';
    end if;
    select * into p from private.policy_versions where id=b.policy_id;
    if data->>'booking_disposition'='complete' then
     update private.bookings set status='completed',service_end_at=coalesce(service_end_at,now()),completed_at=now(),updated_at=now() where id=b.id returning * into b;
     update private.claims set ends_at=greatest(ends_at,now()+(p.turnaround_minutes*interval '1 minute')) where booking_id=b.id;
     insert into private.obligations(consumer_id,provider_id,booking_id,purpose,amount_minor,fee_basis_points,payment_mode)
     values(b.consumer_id,b.provider_id,b.id,'service',b.amount_minor,0,'direct') on conflict(booking_id) do nothing;
     update private.profiles set consecutive_strikes=0,strike_reset_at=now(),updated_at=now() where id=b.consumer_id;
     delete from private.reminders where booking_id=b.id;
     perform private.booking_event(b,u,'resolve_completion',note);
    else
     update private.bookings set status='cancelled',cancellation_actor=u,cancellation_reason=note,strike_applied=false,updated_at=now() where id=b.id returning * into b;
     delete from private.reminders where booking_id=b.id;
     perform private.booking_event(b,u,'dispute_cancelled',note);
    end if;
   end if;
  end if;
  update private.cases set status=decision,assigned_to=u,resolution=note,resolved_at=case when decision in ('resolved','dismissed') then now() else null end where id=cs.id;
  insert into private.case_events(case_id,actor_id,action,note) values(cs.id,u,decision,note); perform private.audit_event(u,'case.'||decision,'case',cs.id,jsonb_build_object('reason',note,'booking_disposition',data->>'booking_disposition'));
  perform private.notify(cs.reporter_id,'case','case',cs.id,'Report updated','Open your report for the investigation outcome.'); result:=jsonb_build_object('id',cs.id,'status',decision);
 when 'moderate_content' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Moderation reason');
  select * into cs from private.cases where id=(data->>'case_id')::uuid;
  if cs.id is null or (cs.entity_type='review' and cs.entity_id<>target)
     or (cs.entity_type='message' and cs.entity_id<>target)
     or (cs.entity_type='conversation' and not exists(select 1 from private.messages m where m.id=target and m.conversation_id=cs.entity_id))
     or cs.entity_type not in ('review','message','conversation') then
   raise exception 'CASE_REQUIRED: Content moderation needs its matching reported case.';
  end if;
  if cs.entity_type='review' then update private.reviews set published=not coalesce((data->>'hidden')::boolean,true) where id=target;
  else update private.messages set hidden=coalesce((data->>'hidden')::boolean,true) where id=target; end if;
  perform private.audit_event(u,'content.moderated',case when cs.entity_type='review' then 'review' else 'message' end,target,jsonb_build_object('case_id',cs.id,'reason',note,'hidden',coalesce((data->>'hidden')::boolean,true))); result:=jsonb_build_object('id',target);
 when 'suspend_user' then
  perform private.require_admin(); target:=(data->>'user_id')::uuid; note:=private.check_text(data->>'reason',5,2000,'Suspension reason');
  decision:=coalesce(data->>'restriction_type','suspension'); if decision not in ('suspension','provider_suspension') or target=u then raise exception 'INVALID_RESTRICTION: Choose another account and a valid suspension type.'; end if;
  insert into private.restrictions(user_id,reason,explanation,created_by) values(target,decision,note,u) returning * into restriction;
  if decision='provider_suspension' then
   update private.provider_applications set previous_status=case when status<>'suspended' then status else previous_status end,status='suspended',feedback=note,updated_at=now() where user_id=target;
  end if;
  perform private.audit_event(u,'restriction.suspend','restriction',restriction.id,jsonb_build_object('reason',note));
  perform private.notify(target,'restriction','restriction',restriction.id,'Account privileges restricted','Open your restrictions for the reason and next steps.'); result:=to_jsonb(restriction);
 when 'clear_suspension' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Reinstatement reason');
  select * into restriction from private.restrictions where id=target and active and reason in ('suspension','provider_suspension') for update;
  if restriction.id is null then raise exception 'RESTRICTION_NOT_FOUND: Review cancellation restrictions through an appeal.'; end if;
  update private.restrictions set active=false,cleared_at=now(),cleared_by=u where id=restriction.id;
  if restriction.reason='provider_suspension' then
   update private.provider_applications pa
   set status=coalesce(
    pa.previous_status,
    (select r.status from private.provider_application_revisions r where r.application_id=pa.id and r.status<>'suspended' order by r.revision desc limit 1),
    case when exists(select 1 from private.audit au where au.entity_type='provider' and au.entity_id=pa.id and au.action='provider.approved')
          and not exists(select 1 from private.audit au where au.entity_type='provider' and au.entity_id=pa.id and au.action in ('provider.rejected','provider.changes_requested')
           and au.created_at > coalesce((select max(au2.created_at) from private.audit au2 where au2.entity_type='provider' and au2.entity_id=pa.id and au2.action='provider.approved'),'-infinity'::timestamptz))
         then 'approved' else 'draft' end
   ),previous_status=null,feedback=note,reviewed_by=u,updated_at=now()
   where pa.user_id=restriction.user_id and pa.status='suspended';
  end if;
  perform private.audit_event(u,'restriction.reinstate','restriction',restriction.id,jsonb_build_object('reason',note)); result:=jsonb_build_object('id',restriction.id);
 when 'exempt_cancellation' then
  perform private.require_admin(); select * into b from private.bookings where id=target and status='cancelled' and strike_applied for update;
  note:=private.check_text(data->>'reason',10,2000,'Exemption reason');
  if b.id is null or not exists(select 1 from private.cases where entity_type='booking' and entity_id=b.id and status in ('open','investigating')) then raise exception 'CASE_REQUIRED: Review a reported qualifying cancellation first.'; end if;
  select * into p from private.policy_versions where id=b.policy_id; if not p.emergency_exemptions then raise exception 'POLICY_FORBIDS_EXEMPTION: The accepted policy does not permit emergency exemptions.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(b.consumer_id::text,0)); update private.bookings set strike_applied=false where id=b.id;
  select least(count(*),3)::integer into n from private.bookings x where x.consumer_id=b.consumer_id and x.strike_applied and x.updated_at>(select strike_reset_at from private.profiles where id=b.consumer_id);
  update private.profiles set consecutive_strikes=n where id=b.consumer_id;
  if n<3 then
   update private.obligations set status='waived' where status='due' and restriction_id in(select id from private.restrictions where user_id=b.consumer_id and active and reason='cancellation');
   update private.restrictions set active=false,cleared_by=u,cleared_at=now() where user_id=b.consumer_id and active and reason='cancellation';
  end if;
  perform private.audit_event(u,'cancellation.exempted','booking',b.id,jsonb_build_object('reason',note)); result:=jsonb_build_object('id',b.id,'strikes',n);
 when 'save_policy' then
  perform private.require_admin(); if data->>'accept_policy' is distinct from 'true' then raise exception 'APPROVAL_REQUIRED: Explicitly approve the operational policy.'; end if;
  note:=private.check_text(data->>'reason',5,2000,'Approval reason'); begins:=coalesce((data->>'effective_at')::timestamptz,now());
  if begins<now()-interval '5 minutes' then raise exception 'INVALID_EFFECTIVE_DATE: New policy versions cannot be backdated.'; end if;
  insert into private.policy_versions(approved,effective_at,fee_basis_points,cancellation_fine_minor,hold_minutes,holds_enabled,reminder_minutes,unpaid_blocks_new,emergency_exemptions,turnaround_minutes,verification_retention_days,chat_retention_days,record_retention_days,approved_by,reason)
  values(true,begins,(data->>'fee_basis_points')::integer,(data->>'cancellation_fine_minor')::bigint,coalesce((data->>'hold_minutes')::integer,30),coalesce((data->>'holds_enabled')::boolean,true),coalesce((data->>'reminder_minutes')::integer,30),coalesce((data->>'unpaid_blocks_new')::boolean,false),coalesce((data->>'emergency_exemptions')::boolean,true),coalesce((data->>'turnaround_minutes')::integer,0),coalesce((data->>'verification_retention_days')::integer,90),coalesce((data->>'chat_retention_days')::integer,180),coalesce((data->>'record_retention_days')::integer,365),u,note) returning * into p;
  perform private.audit_event(u,'policy.approved','policy',p.id,jsonb_build_object('revision',p.revision,'reason',note)); result:=to_jsonb(p);
 when 'request_data','request_closure' then
  if action='request_closure' then
   if exists(select 1 from private.bookings where (consumer_id=u or provider_id=u) and status in ('checked_in','in_progress','completion_pending')) then
    raise exception 'ACTIVE_BOOKING_IN_PROGRESS: Complete or resolve active in-progress bookings before closing your account.';
   end if;
   if exists(
    select 1 from private.bookings bk
    left join private.obligations o on o.booking_id=bk.id
    where bk.status='completed' and (bk.consumer_id=u or bk.provider_id=u)
     and coalesce(o.payment_mode,'direct')='direct'
     and (o.id is null or (bk.consumer_id=u and o.consumer_confirmed is null) or (bk.provider_id=u and o.provider_confirmed is null))
   ) then
    raise exception 'PENDING_PAYMENT_CONFIRMATION: Submit your direct payment confirmation on completed bookings before closing your account.';
   end if;
   for b in select * from private.bookings where (consumer_id=u or provider_id=u) and status in ('pending','confirmed') for update loop
    update private.bookings set status='cancelled',cancellation_actor=u,cancellation_reason='Account closure requested',strike_applied=false,updated_at=now() where id=b.id returning * into b;
    delete from private.reminders where booking_id=b.id;
    perform private.booking_event(b,u,'cancelled','Account closure requested');
   end loop;
  end if;
  insert into private.data_requests(user_id,kind) values(u,case when action='request_data' then 'access' else 'closure' end) returning id into target;
  if action='request_closure' then update private.profiles set account_state='closure_requested',updated_at=now() where id=u; update private.listings set active=false where owner_id=u; end if;
  perform private.audit_event(u,'account.'||action,'account',u,jsonb_build_object('request_id',target)); result:=jsonb_build_object('id',target);
 when 'data_request_decision' then
  perform private.require_admin(); decision:=data->>'status'; note:=private.check_text(data->>'reason',5,2000,'Retention decision');
  if decision not in ('held','completed') then raise exception 'INVALID_DECISION: Choose held or completed.'; end if;
  declare dr private.data_requests; held_now boolean:=false; disp jsonb:=null; export_doc jsonb:=null; export_digest text:=null;
  begin
   select * into dr from private.data_requests where id=target for update;
   if dr.id is null then raise exception 'REQUEST_NOT_FOUND: This data request is unavailable.'; end if;
   held_now:=private.retention_held('account',dr.user_id);
   if dr.kind='closure' and decision='completed' then
    if not exists(select 1 from private.profiles where id=dr.user_id and account_state='closed') then
     raise exception 'CLOSURE_INCOMPLETE: Finalise account closure before marking this closure request completed.';
    end if;
    if not held_now then
     update private.profiles set display_name='Closed account',first_name=null,last_name=null,phone=null,cnic=null,gender=null,updated_at=now() where id=dr.user_id and account_state='closed';
     update private.files set superseded_at=coalesce(superseded_at,now()) where owner_id=dr.user_id and removed_at is null and not private.retention_held('file',id);
    end if;
    disp:=jsonb_build_object('anonymised',not held_now,'retention_held',held_now,'fulfilled_at',now());
   elsif dr.kind='access' and decision='completed' then
    export_doc:=jsonb_build_object(
     'profile',(select to_jsonb(pr) from private.profiles pr where pr.id=dr.user_id),
     'vehicles',coalesce((select jsonb_agg(to_jsonb(x)) from private.vehicles x where x.user_id=dr.user_id),'[]'::jsonb),
     'bookings',coalesce((select jsonb_agg(private.booking_json(x,dr.user_id)) from private.bookings x where x.consumer_id=dr.user_id or x.provider_id=dr.user_id),'[]'::jsonb),
     'obligations',coalesce((select jsonb_agg(to_jsonb(x)-'fee_basis_points') from private.obligations x where x.consumer_id=dr.user_id or x.provider_id=dr.user_id),'[]'::jsonb),
     'payments',coalesce((select jsonb_agg(to_jsonb(x)-'evidence_digest'-'checkout') from private.payment_attempts x where x.consumer_id=dr.user_id),'[]'::jsonb),
     'provider_application',(select to_jsonb(x) from private.provider_applications x where x.user_id=dr.user_id),
     'reviews',coalesce((select jsonb_agg(to_jsonb(x)) from private.reviews x where x.consumer_id=dr.user_id),'[]'::jsonb),
     'messages',coalesce((select jsonb_agg(to_jsonb(x)) from private.messages x join private.conversations c on c.id=x.conversation_id where x.sender_id=dr.user_id and private.conversation_accessible(c)),'[]'::jsonb));
    export_digest:=encode(extensions.digest(convert_to(export_doc::text,'UTF8'),'sha256'),'hex');
    disp:=jsonb_build_object(
     'export_sha256',export_digest,
     'fulfilled_at',now(),
     'record_counts',jsonb_build_object(
      'vehicles',jsonb_array_length(export_doc->'vehicles'),
      'bookings',jsonb_array_length(export_doc->'bookings'),
      'obligations',jsonb_array_length(export_doc->'obligations'),
      'payments',jsonb_array_length(export_doc->'payments'),
      'reviews',jsonb_array_length(export_doc->'reviews'),
      'messages',jsonb_array_length(export_doc->'messages')));
   end if;
   update private.data_requests set status=decision,reason=note,disposition=coalesce(disp,disposition),completed_at=case when decision='completed' then now() else null end where id=dr.id;
   perform private.audit_event(u,'data_request.'||decision,'data_request',dr.id,jsonb_build_object('kind',dr.kind,'user_id',dr.user_id,'retention_held',held_now,'reason',note,'disposition',disp));
   result:=jsonb_build_object('id',target,'status',decision,'disposition',disp);
  end;
 when 'remove_file' then
  select * into f from private.files where id=target and owner_id=u and removed_at is null for update;
  if f.id is null or not private.owns_entity(u,f.entity_type,f.entity_id) then raise exception 'FILE_LOCKED: Submitted evidence cannot be removed.'; end if;
  update private.files set superseded_at=now() where id=f.id; result:=jsonb_build_object('id',f.id);
 else raise exception 'UNKNOWN_COMMAND: Unsupported command.';
 end case;
 if result is null then result:=jsonb_build_object('saved',true); end if;
 insert into private.request_cache(user_id,request_id,action,payload_hash,response) values(u,request_id,action,payload_hash,result);
 return result;
end $$;

create or replace function private.pnc_system(action text,data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare result jsonb; a private.payment_attempts; o private.obligations; e private.earnings; r private.restrictions; f private.files;
 p private.policy_versions; b private.bookings; event record; job record; target uuid; fee bigint; n uuid; state text;
begin
 if auth.jwt()->>'role' is distinct from 'service_role' then raise exception 'FORBIDDEN: A server credential is required.' using errcode='42501'; end if;
 if jsonb_typeof(data)<>'object' or length(data::text)>262144 then raise exception 'INVALID_REQUEST: Invalid server operation.'; end if;
 if data ? 'correlation_id' and coalesce(data->>'correlation_id','') ~* '^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$' then
  perform set_config('pnc.correlation_id',(data->>'correlation_id')::uuid::text,true);
 end if;
 if data ? 'id' then target:=(data->>'id')::uuid; end if;
 case action
 when 'account_state' then
  select jsonb_build_object('state',account_state) into result from private.profiles where id=(data->>'user_id')::uuid;
 when 'closures_to_finalize' then
  select coalesce(jsonb_agg(jsonb_build_object('user_id',id)),'[]'::jsonb) into result from private.profiles where account_state='closure_requested';
 when 'configure_environment' then
  update private.runtime_config set environment=data->>'environment',gateway_settlement_approved=coalesce((data->>'gateway_settlement_approved')::boolean,false),updated_at=now() where id;
  perform private.audit_event(null,'environment.configured','system',null,data); result:=jsonb_build_object('saved',true);
 when 'claim_gateway_operation' then
  if data->>'operation'='initiate' then
   update private.payment_attempts set status='pending',updated_at=now() where id=target and status='initiated' returning * into a;
  elsif data->>'operation'='refund' then
   update private.payment_attempts set refund_state='pending',updated_at=now() where id=target and status='paid' and refund_state='requested' returning * into a;
  else raise exception 'INVALID_OPERATION: Unsupported gateway operation.'; end if;
  if a.id is not null then result:=to_jsonb(a)||jsonb_build_object('claimed',true);
  else select to_jsonb(x)||jsonb_build_object('claimed',false) into result from private.payment_attempts x where x.id=target; end if;
 when 'payment_checkout' then
  update private.payment_attempts set status='pending',checkout=data->'checkout',updated_at=now() where id=target and status='initiated';
  result:=jsonb_build_object('saved',found);
 when 'payment_unknown' then
  update private.payment_attempts set status='unknown',updated_at=now(),response_code=left(data->>'response_code',80) where id=target and status in ('initiated','pending','unknown');
  perform private.audit_event(null,'payment.unknown','payment',target,jsonb_build_object('code',data->>'response_code')); result:=jsonb_build_object('saved',true);
 when 'payment_lookup' then
  select to_jsonb(x) into result from private.payment_attempts x where (target is not null and x.id=target) or (data ? 'reference' and x.reference=data->>'reference');
 when 'payment_verified' then
  select * into a from private.payment_attempts where id=target; if a.id is null then raise exception 'PAYMENT_NOT_FOUND: Unknown gateway reference.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(a.consumer_id::text,0));
  select * into a from private.payment_attempts where id=target for update; if a.id is null then raise exception 'PAYMENT_NOT_FOUND: Unknown gateway reference.'; end if;
  select * into o from private.obligations where id=a.obligation_id for update;
  if data->>'reference' is distinct from a.reference or data->>'provider' is distinct from a.provider or
     (data->>'amount_minor')::bigint is distinct from a.amount_minor or data->>'currency' is distinct from 'PKR' or
     data->>'environment' is distinct from a.environment or data->>'authenticated' is distinct from 'true' or
     coalesce(data->>'evidence_digest','') !~ '^[0-9a-f]{64}$' then raise exception 'PAYMENT_MISMATCH: Authenticated gateway evidence does not match this attempt.'; end if;
  state:=data->>'status'; if state not in ('paid','failed','pending','unknown','reversed') then raise exception 'INVALID_GATEWAY_STATE: Invalid verified payment status.'; end if;
  if a.status='reversed' or (a.status='paid' and state<>'reversed') then return to_jsonb(a)-'checkout'; end if;
  if state='paid' then
   if exists(select 1 from private.payment_attempts where obligation_id=o.id and status='paid' and id<>a.id) then
    -- Preserve evidence of the second actual charge and open a refund case;
    -- never credit provider earnings a second time.
    insert into private.cases(reporter_id,entity_type,entity_id,category,explanation) values(o.consumer_id,'payment',a.id,'Duplicate gateway charge','An authenticated gateway result reported a second charge. Refund investigation is required.');
    perform private.audit_event(null,'payment.duplicate_charge','payment',a.id,jsonb_build_object('evidence_digest',data->>'evidence_digest'));
    update private.payment_attempts set status='paid',duplicate_charge=true,verified_at=coalesce(verified_at,now()),gateway_transaction_id=data->>'gateway_transaction_id',evidence_digest=data->>'evidence_digest',response_code=left(data->>'response_code',80),updated_at=now() where id=a.id returning * into a;
    perform private.notify(o.consumer_id,'payment','payment',a.id,'Duplicate charge needs review','A second charge was verified. It has not created a second earning; an administrator must investigate and refund it.');
    return (to_jsonb(a)-'checkout')||jsonb_build_object('requires_refund_review',true);
   end if;
   if o.status='waived' then
    insert into private.cases(reporter_id,entity_type,entity_id,category,explanation) values(o.consumer_id,'payment',a.id,'Payment after waiver','A gateway completed a payment after the obligation was waived. Refund investigation is required.');
   else
    update private.obligations set status='paid',paid_at=now() where id=o.id;
    if o.purpose='service' then
     fee:=floor((o.amount_minor::numeric*o.fee_basis_points+5000)/10000)::bigint;
     insert into private.earnings(provider_id,obligation_id,payment_attempt_id,gross_minor,fee_minor,net_minor) values(o.provider_id,o.id,a.id,o.amount_minor,fee,o.amount_minor-fee) on conflict(obligation_id) do nothing;
     perform private.notify(o.provider_id,'payment','booking',o.booking_id,'Service payment verified','The provider earning and service fee are recorded. Settlement is shown separately.');
    else
     update private.restrictions set active=false,cleared_at=now() where id=o.restriction_id and reason='cancellation' and active;
     if found then update private.profiles set consecutive_strikes=0,strike_reset_at=now() where id=o.consumer_id; end if;
     perform private.restore_due_fine_restriction(o.consumer_id);
     perform private.notify(o.consumer_id,'restriction','restriction',o.restriction_id,'Fine payment verified','The related cancellation restriction has been cleared. Other restrictions are evaluated separately.');
    end if;
   end if;
   perform private.notify(o.consumer_id,'payment','payment',a.id,'Payment verified',case when a.environment='sandbox' then 'Test transaction verified. No live payment is claimed.' else 'Your payment has been verified by the gateway.' end);
  elsif state='reversed' then
   if a.status<>'paid' then raise exception 'INVALID_REVERSAL: A successful payment is required before reversal.'; end if;
   if not a.duplicate_charge and o.status<>'waived' then update private.obligations set status='reversed' where id=o.id; end if;
   if a.duplicate_charge then
    -- Refunding the excess charge must not reverse the original fulfilment,
    -- provider earning or fine clearance.
    perform private.audit_event(null,'payment.duplicate_charge_reversed','payment',a.id,jsonb_build_object('reference',a.reference));
   elsif o.purpose='service' then
    select * into e from private.earnings where obligation_id=o.id for update;
    if e.id is not null then
     update private.earnings set reversed=true where id=e.id;
     insert into private.adjustments(earning_id,amount_minor,gateway_reference,reason) values(e.id,-e.net_minor,'REV-'||a.reference,'Authenticated gateway reversal.') on conflict(gateway_reference) do nothing;
    end if;
   elsif o.status<>'waived' then
    update private.obligations set status='due',paid_at=null where id=o.id;
    perform private.restore_due_fine_restriction(o.consumer_id);
   end if;
   perform private.notify(o.consumer_id,'payment','payment',a.id,'Payment reversed','The gateway confirmed a reversal. Open the payment for its updated obligation status.');
  end if;
  update private.payment_attempts set status=state,verified_at=case when state='paid' then coalesce(verified_at,now()) else verified_at end,reversed_at=case when state='reversed' then now() else reversed_at end,refund_state=case when state='reversed' then 'verified' else refund_state end,gateway_transaction_id=coalesce(data->>'gateway_transaction_id',gateway_transaction_id),evidence_digest=data->>'evidence_digest',response_code=left(data->>'response_code',80),updated_at=now() where id=a.id returning * into a;
  perform private.audit_event(null,'payment.verified_'||state,'payment',a.id,jsonb_build_object('reference',a.reference,'environment',a.environment,'evidence_digest',a.evidence_digest)); result:=to_jsonb(a)-'checkout';
 when 'file_exists' then
  target:=(data->>'file_id')::uuid;
  perform pg_advisory_xact_lock(hashtextextended(target::text,2));
  select jsonb_build_object('exists',exists(select 1 from private.files where id=target and removed_at is null)) into result;
 when 'abort_file_upload' then
  target:=(data->>'file_id')::uuid;
  perform pg_advisory_xact_lock(hashtextextended(target::text,2));
  if exists(select 1 from private.files where id=target and removed_at is null) then
   result:=jsonb_build_object('should_delete',false,'recorded',true);
  else
   insert into private.aborted_uploads(file_id) values(target) on conflict(file_id) do nothing;
   result:=jsonb_build_object('should_delete',true,'recorded',false);
  end if;
 when 'record_file' then
  target:=(data->>'file_id')::uuid;
  perform pg_advisory_xact_lock(hashtextextended(target::text,2));
  if exists(select 1 from private.aborted_uploads where file_id=target) then
   raise exception 'UPLOAD_ABORTED: This upload was aborted during reconciliation and must be retried.';
  end if;
  select * into f from private.files where id=target;
  if f.id is not null then return to_jsonb(f)-'path'; end if;
  if not private.owns_entity((data->>'owner_id')::uuid,data->>'entity_type',(data->>'entity_id')::uuid) or
    not exists(select 1 from private.profiles where id=(data->>'owner_id')::uuid and account_state='active') then raise exception 'FILE_OWNER_CHANGED: The attachment is no longer editable.'; end if;
  if data->>'path' is distinct from (data->>'owner_id')||'/'||target::text then raise exception 'INVALID_FILE_PATH: Unexpected object key.'; end if;
  if data->>'scan_status' is distinct from 'clean' then raise exception 'UNSAFE_FILE: The attachment did not pass security checks.'; end if;
  if data->>'entity_type' in ('provider','listing') then update private.files set superseded_at=now() where owner_id=(data->>'owner_id')::uuid and entity_type=data->>'entity_type' and entity_id=(data->>'entity_id')::uuid and category=data->>'category' and superseded_at is null; end if;
  insert into private.files(id,owner_id,entity_type,entity_id,category,path,mime_type,size_bytes,sha256,scan_status)
  values(target,(data->>'owner_id')::uuid,data->>'entity_type',(data->>'entity_id')::uuid,data->>'category',data->>'path',data->>'mime_type',(data->>'size_bytes')::integer,data->>'sha256','clean') returning * into f;
  perform private.audit_event(f.owner_id,'file.uploaded',f.entity_type,f.entity_id,jsonb_build_object('file_id',f.id,'sha256',f.sha256)); result:=to_jsonb(f)-'path';
 when 'lease_push' then
  with candidates as(select id from private.push_outbox where ((state='pending' and available_at<=now()) or (state='leased' and lease_until<now())) and attempts<5 order by created_at limit 50 for update skip locked),
  leased as(update private.push_outbox set state='leased',lease_until=now()+interval '2 minutes',attempts=attempts+1 where id in(select id from candidates) returning *)
  select coalesce(jsonb_agg(to_jsonb(o)||jsonb_build_object('event',to_jsonb(e),'tokens',coalesce((select jsonb_agg(t.token) from private.device_tokens t where t.user_id=e.user_id and not(t.token=any(o.delivered_tokens))),'[]'::jsonb),'push_enabled',p.push_enabled)),'[]'::jsonb) into result
  from leased o join public.pnc_events e on e.id=o.event_id join private.profiles p on p.id=e.user_id;
 when 'record_push_token_delivered' then
  update private.push_outbox
  set delivered_tokens=case
   when coalesce(data->>'token','')<>'' and not((data->>'token')=any(delivered_tokens))
   then array_append(delivered_tokens,data->>'token')
   else delivered_tokens end
  where id=target and state='leased';
  result:=jsonb_build_object('saved',found);
 when 'finish_push' then
  update private.push_outbox set
   delivered_tokens=case when data ? 'delivered_tokens' and jsonb_typeof(data->'delivered_tokens')='array'
    then array(select distinct tok from unnest(delivered_tokens || array(select jsonb_array_elements_text(data->'delivered_tokens'))) tok)
    else delivered_tokens end,
   state=case
    when data->>'status'='skipped' then 'skipped'
    when data->>'delivered'='true' or data->>'status'='delivered' then 'delivered'
    when attempts>=5 then 'failed'
    else 'pending' end,
   available_at=now()+(power(2,attempts)::integer*interval '1 minute'),lease_until=null,last_error=left(data->>'error_code',100) where id=target and state='leased';
  result:=jsonb_build_object('saved',true);
 when 'invalid_token' then delete from private.device_tokens where token=data->>'token'; result:=jsonb_build_object('removed',true);
 when 'housekeeping' then
  for b in select * from private.bookings where status='pending' and expires_at<=now() order by id for update skip locked loop
   update private.bookings set status='expired',updated_at=now() where id=b.id returning * into b; perform private.booking_event(b,null,'expired');
  end loop;
  for job in select x.*,b.consumer_id,b.provider_id from private.reminders x join private.bookings b on b.id=x.booking_id where x.delivered_at is null and x.due_at<=now() and b.status='confirmed' and b.starts_at>now() for update of x skip locked loop
   if exists(select 1 from private.profiles where id=job.consumer_id and reminders_enabled) then perform private.notify(job.consumer_id,'reminder','booking',job.booking_id,'Upcoming booking','Your confirmed booking is approaching. Open the booking for its time and directions.'); end if;
   if exists(select 1 from private.profiles where id=job.provider_id and reminders_enabled) then perform private.notify(job.provider_id,'reminder','booking',job.booking_id,'Upcoming reservation','A confirmed reservation is approaching. Open it to prepare for arrival.'); end if;
   update private.reminders set delivered_at=now() where booking_id=job.booking_id;
  end loop;
  delete from private.reminders x using private.bookings b where x.booking_id=b.id and b.status<>'confirmed';
  for a in select * from private.payment_attempts where status in ('initiated','pending','unknown') and created_at<now()-interval '15 minutes' and not exists(select 1 from private.audit where entity_id=payment_attempts.id and action='payment.overdue_alert') loop
   perform private.audit_event(null,'payment.overdue_alert','payment',a.id,jsonb_build_object('status',a.status));
   for event in select user_id from private.admin_roles loop perform private.notify(event.user_id,'operations','payment',a.id,'Payment needs reconciliation','A payment remains unresolved beyond fifteen minutes.'); end loop;
  end loop;
  delete from private.rate_windows where window_at<now()-interval '1 day';
  -- Cache entries are kept seven days; clients retain command IDs and never
  -- retry a very old command silently. Business uniqueness constraints remain.
  delete from private.request_cache where created_at<now()-interval '7 days';
  delete from private.aborted_uploads where aborted_at<now()-interval '7 days';
  select * into p from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1;
  if p.id is not null then
   delete from private.messages m where created_at<now()-(p.chat_retention_days*interval '1 day') and not private.retention_held('message',m.id);
   -- General record-retention disposal driven by p.record_retention_days (#43).
   delete from private.quotes q where q.created_at<now()-(p.record_retention_days*interval '1 day') and not exists(select 1 from private.bookings bk where bk.quote_id=q.id);
   delete from private.push_outbox po where po.created_at<now()-(p.record_retention_days*interval '1 day') and po.state in ('delivered','skipped','failed');
   delete from public.pnc_events ev where ev.created_at<now()-(p.record_retention_days*interval '1 day') and not exists(select 1 from private.push_outbox po where po.event_id=ev.id);
   for event in select id from private.profiles pr where pr.account_state='closed' and pr.display_name<>'Closed account' and pr.updated_at<now()-(p.record_retention_days*interval '1 day') and not private.retention_held('account',pr.id) loop
    update private.profiles set display_name='Closed account',first_name=null,last_name=null,phone=null,cnic=null,gender=null,updated_at=now() where id=event.id;
    perform private.audit_event(null,'account.retention_anonymised','account',event.id,jsonb_build_object('record_retention_days',p.record_retention_days));
   end loop;
   update private.files f
   set superseded_at=coalesce(f.superseded_at,now())
   from private.profiles pr
   where f.owner_id=pr.id and pr.account_state='closed'
    and pr.updated_at<now()-(p.record_retention_days*interval '1 day')
    and f.removed_at is null and f.superseded_at is null
    and not private.retention_held('account',pr.id)
    and not private.retention_held('file',f.id);
  end if;
  result:=jsonb_build_object('completed',true,'at',now());
 when 'files_to_purge' then
  perform pg_advisory_xact_lock(hashtextextended('pnc:retention_purge',0));
  select * into p from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1;
  with eligible as (
   select f.id from private.files f
   where (
     (f.removed_at is not null and f.storage_removed_at is null)
     or (p.id is not null and f.superseded_at<now()-(p.verification_retention_days*interval '1 day') and f.removed_at is null and not private.retention_held('file',f.id))
    )
    and (f.purge_claimed_at is null or f.purge_claimed_at<now()-interval '15 minutes')
   order by f.removed_at nulls last,f.superseded_at,f.id limit 50 for update skip locked
  ), claimed as (
   update private.files f set purge_claimed_at=now() from eligible e where f.id=e.id returning f.id,f.path
  )
  select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'path',x.path)),'[]'::jsonb) into result from claimed x;
 when 'file_purge_check' then
  perform pg_advisory_xact_lock(hashtextextended('pnc:retention_purge',0));
  select * into f from private.files where id=target for update;
  if f.id is not null and f.removed_at is not null and f.storage_removed_at is null then
   result:=jsonb_build_object('eligible',true,'id',f.id,'path',f.path);
  elsif f.id is not null and f.removed_at is null and f.purge_claimed_at is not null and not private.retention_held('file',f.id) then
   update private.files set removed_at=now() where id=f.id;
   result:=jsonb_build_object('eligible',true,'id',f.id,'path',f.path);
  else
   update private.files set purge_claimed_at=null where id=target and removed_at is null;
   result:=jsonb_build_object('eligible',false,'id',target);
  end if;
 when 'file_purge_failed' then
  update private.files set purge_claimed_at=null where id=target and storage_removed_at is null;
  result:=jsonb_build_object('released',true);
 when 'file_purged' then
  update private.files set removed_at=coalesce(removed_at,now()),storage_removed_at=now(),purge_claimed_at=null where id=target and (superseded_at is not null or removed_at is not null) and storage_removed_at is null;
  result:=jsonb_build_object('removed',found);
 when 'close_account' then
  target:=(data->>'user_id')::uuid;
  if exists(select 1 from private.profiles where id=target and account_state='closed') then return jsonb_build_object('closed',true); end if;
  if not exists(select 1 from private.profiles where id=target and account_state='closure_requested') then raise exception 'CLOSURE_NOT_REQUESTED: Account closure must be requested by the account owner.'; end if;
  delete from private.device_tokens where user_id=target;
  delete from private.favourites where user_id=target;
  update private.vehicles v set archived=true where v.user_id=target and not v.archived and not exists(select 1 from private.bookings bk where bk.vehicle_id=v.id and bk.status in ('pending','confirmed','checked_in','in_progress','completion_pending'));
  delete from auth.sessions where user_id=target;
  update private.profiles set account_state='closed',push_enabled=false,reminders_enabled=false,updated_at=now() where id=target;
  perform private.audit_event(target,'account.sessions_revoked','account',target); result:=jsonb_build_object('closed',true);
 when 'record_settlement' then
  if not (select gateway_settlement_approved from private.runtime_config where id) or data->>'authenticated' is distinct from 'true' or coalesce(data->>'evidence_digest','') !~ '^[0-9a-f]{64}$' then raise exception 'SETTLEMENT_NOT_APPROVED: Verified settlement evidence and an accepted merchant arrangement are required.'; end if;
  target:=(data->>'provider_id')::uuid;
  perform pg_advisory_xact_lock(hashtextextended(target::text,1));
  if not exists(select 1 from private.provider_payout_destinations where provider_id=target and recipient_reference=data->>'recipient_reference') or
    data->>'currency' is distinct from 'PKR' or data->>'environment' is distinct from (select environment from private.runtime_config where id) then raise exception 'SETTLEMENT_MISMATCH: Settlement recipient, currency and environment must match the approved arrangement.'; end if;
  if jsonb_typeof(data->'earning_ids')<>'array' or jsonb_array_length(data->'earning_ids') not between 1 and 500 or
    (select count(distinct value) from jsonb_array_elements_text(data->'earning_ids'))<>jsonb_array_length(data->'earning_ids') or
    exists(select 1 from jsonb_array_elements_text(data->'earning_ids') x where not exists(select 1 from private.earnings e where e.id=x.value::uuid and e.provider_id=target and not e.reversed)) then raise exception 'INVALID_EARNINGS: Choose unique verified earnings belonging to this provider.'; end if;
  if exists(select 1 from private.settlements where gateway_reference=data->>'reference') then return jsonb_build_object('recorded',true,'reused',true); end if;
  if data->>'status' not in ('pending','settled','failed','reversed') then raise exception 'INVALID_SETTLEMENT: Unrecognised settlement state.'; end if;
  if data->>'status'='settled' then
   if (data->>'amount_minor')::bigint is distinct from (select coalesce(sum(net_minor),0) from private.earnings where id in(select value::text::uuid from jsonb_array_elements_text(data->'earning_ids')) and provider_id=target and not reversed and not exists(select 1 from private.settlement_earnings s where s.earning_id=earnings.id)) then raise exception 'SETTLEMENT_MISMATCH: The settlement does not match unallocated verified provider earnings.'; end if;
  end if;
  insert into private.settlements(provider_id,amount_minor,gateway_reference,status,evidence_digest,recorded_by,settled_at) values(target,(data->>'amount_minor')::bigint,data->>'reference',data->>'status',data->>'evidence_digest',(data->>'actor_id')::uuid,case when data->>'status'='settled' then now() else null end) returning id into n;
  if data->>'status'='settled' then insert into private.settlement_earnings(settlement_id,earning_id) select n,value::text::uuid from jsonb_array_elements_text(data->'earning_ids'); end if;
  perform private.audit_event((data->>'actor_id')::uuid,'settlement.verified','settlement',n,jsonb_build_object('reference',data->>'reference','status',data->>'status'));
  result:=jsonb_build_object('id',n,'status',data->>'status');
 else raise exception 'UNKNOWN_SYSTEM_ACTION: Unsupported server operation.';
 end case; return coalesce(result,'null'::jsonb);
end $$;

-- 11. Revoke direct execution of internal helpers
revoke all on function private.auth_profile_created() from public,anon,authenticated;
revoke all on function private.direct_payment_status(boolean,boolean) from public,anon,authenticated;
revoke all on function private.retention_context(text,uuid) from public,anon,authenticated;
revoke all on function private.retention_held(text,uuid) from public,anon,authenticated;
grant execute on function private.pnc_read(text,jsonb) to authenticated;
grant execute on function private.pnc_mutate(text,jsonb,uuid) to authenticated;
grant execute on function private.pnc_system(text,jsonb) to service_role;

-- 12. Append direct-payment policy version with independent terms/privacy versions (2026-12-02)
-- based ONLY on the currently effective approved policy (effective_at <= now())
do 
declare latest private.policy_versions;
begin
 select * into latest from private.policy_versions where approved and effective_at <= now() order by effective_at desc, revision desc limit 1;
 if latest.id is null or latest.terms_version <> '2026-12-02' or latest.privacy_version <> '2026-12-02' then
  insert into private.policy_versions(
   approved,fee_basis_points,cancellation_fine_minor,hold_minutes,holds_enabled,
   reminder_minutes,unpaid_blocks_new,emergency_exemptions,turnaround_minutes,
   terms_version,privacy_version,
   verification_retention_days,chat_retention_days,record_retention_days,reason)
  values(
   true,0,coalesce(latest.cancellation_fine_minor,20000),coalesce(latest.hold_minutes,30),coalesce(latest.holds_enabled,true),
   coalesce(latest.reminder_minutes,30),false,coalesce(latest.emergency_exemptions,true),coalesce(latest.turnaround_minutes,0),
   '2026-12-02','2026-12-02',
   coalesce(latest.verification_retention_days,90),coalesce(latest.chat_retention_days,180),coalesce(latest.record_retention_days,365),
   'Updated terms (2026-12-02), privacy notice (2026-12-02), and direct-payment participant confirmation baseline.'
  );
 end if;
end ;
commit;
