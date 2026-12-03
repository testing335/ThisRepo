-- Park N' Charge: reviewable schema source. scripts/deploy-backend.sh creates
-- the migration through the Supabase CLI before applying this source.
begin;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists postgis with schema extensions;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table private.profiles (
 id uuid primary key references auth.users(id), display_name text not null check(length(display_name) between 2 and 80),
 first_name text check(first_name is null or length(first_name) between 1 and 40),
 last_name text check(last_name is null or length(last_name) between 1 and 40),
 cnic text check(cnic is null or length(cnic) between 5 and 25),
 gender text check(gender is null or gender in ('male','female','other','prefer_not_to_say')),
 city text not null default 'Lahore' check(length(city)<=80), phone text check(length(phone)<=30),
 account_state text not null default 'active' check(account_state in ('active','closure_requested','closed')),
 theme text not null default 'system' check(theme in ('system','light','dark')),
 push_enabled boolean not null default false, reminders_enabled boolean not null default true,
 terms_version text not null, privacy_version text not null, consent_at timestamptz not null default now(),
 consecutive_strikes integer not null default 0 check(consecutive_strikes between 0 and 3), strike_reset_at timestamptz not null default now(),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table private.admin_roles (user_id uuid primary key references private.profiles(id), granted_by uuid, granted_at timestamptz not null default now());
create table private.policy_versions (
 id uuid primary key default gen_random_uuid(), revision bigint generated always as identity unique,
 approved boolean not null default false, effective_at timestamptz not null default now(),
 fee_basis_points integer not null check(fee_basis_points between 0 and 10000),
 cancellation_fine_minor bigint check(cancellation_fine_minor between 1 and 100000000),
 hold_minutes integer not null default 30 check(hold_minutes between 1 and 120),
 holds_enabled boolean not null default true, reminder_minutes integer not null default 30 check(reminder_minutes between 1 and 1440),
 unpaid_blocks_new boolean not null default false, emergency_exemptions boolean not null default true,
 turnaround_minutes integer not null default 0 check(turnaround_minutes between 0 and 120),
 terms_version text not null default '2026-12-02', privacy_version text not null default '2026-12-02',
 verification_retention_days integer not null default 90 check(verification_retention_days between 1 and 3650),
 chat_retention_days integer not null default 180 check(chat_retention_days between 1 and 3650),
 record_retention_days integer not null default 365 check(record_retention_days between 30 and 3650),
 approved_by uuid references private.profiles(id), reason text not null check(length(reason) between 3 and 2000),
 created_at timestamptz not null default now()
);
-- The service owner authorised editable initial charges on 2026-10-07.
-- default_policy.sql creates that initial version; later admin edits append
-- versions and never rewrite an already accepted quote or issued obligation.
create table private.provider_applications (
 id uuid primary key default gen_random_uuid(), user_id uuid not null unique references private.profiles(id),
 legal_name text not null check(length(legal_name) between 2 and 120), identity_number text not null check(length(identity_number) between 5 and 80),
 phone text check(phone is null or length(phone) between 7 and 30),
 permission_description text not null check(length(permission_description) between 10 and 4000),
 liability_consent boolean not null default false, liability_consent_at timestamptz, liability_version text,
 status text not null default 'draft' check(status in ('draft','pending','approved','changes_requested','rejected','suspended')),
 previous_status text check(previous_status is null or previous_status in ('draft','pending','approved','changes_requested','rejected')),
 feedback text, revision integer not null default 1, submitted_at timestamptz, reviewed_by uuid references private.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table private.provider_application_revisions (
 id uuid primary key default gen_random_uuid(), application_id uuid not null references private.provider_applications(id),
 revision integer not null, snapshot jsonb not null, created_at timestamptz not null default now(), unique(application_id,revision)
);
create table private.resources (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references private.profiles(id),
 label text not null check(length(label) between 2 and 100), kind text not null check(kind in ('parking','charging')),
 capacity integer not null default 1 check(capacity between 1 and 100), connector text,
 power_kw numeric(7,2) check(power_kw>0 and power_kw<=1000), opening jsonb not null default '[]'::jsonb,
 active boolean not null default true, created_at timestamptz not null default now(),
 check(kind='parking' or (connector is not null and length(connector) between 2 and 80 and power_kw is not null))
);
create index resources_owner_idx on private.resources(owner_id);
create table private.provider_payout_destinations (
 provider_id uuid primary key references private.profiles(id), recipient_reference text not null check(length(recipient_reference) between 3 and 200),
 approved_by uuid not null references private.profiles(id), reason text not null check(length(reason) between 5 and 2000), approved_at timestamptz not null default now()
);
create table private.blackouts (
 id uuid primary key default gen_random_uuid(), resource_id uuid not null references private.resources(id),
 starts_at timestamptz not null, ends_at timestamptz not null, reason text not null check(length(reason)<=500), check(starts_at<ends_at)
);
create index blackouts_interval_idx on private.blackouts(resource_id,starts_at,ends_at);
create table private.listings (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references private.profiles(id),
 active boolean not null default false, paused_by_owner boolean not null default false, archived boolean not null default false, approved_revision_id uuid,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table private.listing_revisions (
 id uuid primary key default gen_random_uuid(), listing_id uuid not null references private.listings(id), version integer not null,
 title text not null check(length(title) between 3 and 100), description text not null check(length(description) between 10 and 4000),
 service_type text not null check(service_type in ('parking','charging','combined')), address text not null check(length(address) between 5 and 500),
 location extensions.geography(Point,4326) not null, vehicle_types text[] not null check(cardinality(vehicle_types) between 1 and 8),
 access_instructions text not null default '' check(length(access_instructions)<=2000),
 rate_minor bigint not null check(rate_minor between 1 and 100000000), unit_minutes integer not null check(unit_minutes in (15,30,60,120,1440)),
 status text not null default 'draft' check(status in ('draft','pending','approved','changes_requested','rejected')),
 feedback text, reviewed_by uuid references private.profiles(id), created_at timestamptz not null default now(),
 unique(listing_id,version)
);
alter table private.listings add constraint listings_approved_revision_fk foreign key(approved_revision_id) references private.listing_revisions(id);
create index listing_location_idx on private.listing_revisions using gist(location);
create index listing_review_idx on private.listing_revisions(status,created_at);
create index listings_owner_idx on private.listings(owner_id);
create table private.listing_resources (
 revision_id uuid not null references private.listing_revisions(id), resource_id uuid not null references private.resources(id),
 quantity integer not null default 1 check(quantity between 1 and 100), primary key(revision_id,resource_id)
);
create table private.vehicles (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id),
 label text not null check(length(label) between 2 and 100), category text not null check(category in ('car','motorcycle','scooter','van')),
 electric boolean not null default false, connector text, registration text check(length(registration)<=30),
 archived boolean not null default false, created_at timestamptz not null default now(), check(not electric or connector is not null)
);
create table private.quotes (
 id uuid primary key default gen_random_uuid(), consumer_id uuid not null references private.profiles(id),
 listing_id uuid not null references private.listings(id), revision_id uuid not null references private.listing_revisions(id),
 vehicle_id uuid not null references private.vehicles(id), starts_at timestamptz not null, ends_at timestamptz not null,
 amount_minor bigint not null, policy_id uuid not null references private.policy_versions(id), snapshot jsonb not null,
 expires_at timestamptz not null, consumed boolean not null default false, created_at timestamptz not null default now(), check(starts_at<ends_at)
);
create table private.bookings (
 id uuid primary key default gen_random_uuid(), quote_id uuid not null unique references private.quotes(id),
 consumer_id uuid not null references private.profiles(id), provider_id uuid not null references private.profiles(id),
 listing_id uuid not null references private.listings(id), revision_id uuid not null references private.listing_revisions(id),
 vehicle_id uuid not null references private.vehicles(id), starts_at timestamptz not null, ends_at timestamptz not null,
 status text not null default 'pending' check(status in ('pending','confirmed','checked_in','in_progress','completion_pending','completed','cancelled','declined','expired')),
 expires_at timestamptz not null, hold_enabled boolean not null, amount_minor bigint not null check(amount_minor>0),
 policy_id uuid not null references private.policy_versions(id), snapshot jsonb not null,
 cancellation_actor uuid references private.profiles(id), cancellation_reason text, strike_applied boolean not null default false,
 check_in_at timestamptz, service_start_at timestamptz, service_end_at timestamptz, completed_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(), check(starts_at<ends_at), check(consumer_id<>provider_id)
);
create index bookings_consumer_idx on private.bookings(consumer_id,created_at desc);
create index bookings_provider_idx on private.bookings(provider_id,created_at desc);
create index bookings_state_idx on private.bookings(status,expires_at);
create table private.claims (
 booking_id uuid not null references private.bookings(id), resource_id uuid not null references private.resources(id),
 quantity integer not null check(quantity>0), starts_at timestamptz not null, ends_at timestamptz not null,
 primary key(booking_id,resource_id), check(starts_at<ends_at)
);
create index claims_resource_interval_idx on private.claims(resource_id,starts_at,ends_at);
create table private.booking_events (
 id uuid primary key default gen_random_uuid(), booking_id uuid not null references private.bookings(id),
 actor_id uuid references private.profiles(id), event text not null, reason text, created_at timestamptz not null default now()
);
create table private.restrictions (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id),
 reason text not null check(reason in ('cancellation','suspension','provider_suspension')),
 explanation text not null, active boolean not null default true, policy_id uuid references private.policy_versions(id),
 created_by uuid references private.profiles(id), cleared_by uuid references private.profiles(id), cleared_at timestamptz,
 created_at timestamptz not null default now()
);
create unique index one_active_cancellation_idx on private.restrictions(user_id) where active and reason='cancellation';
create table private.appeals (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id), restriction_id uuid not null references private.restrictions(id),
 explanation text not null check(length(explanation) between 10 and 4000),
 status text not null default 'pending' check(status in ('pending','approved','rejected')), decision_reason text, reviewed_by uuid references private.profiles(id),
 created_at timestamptz not null default now(), reviewed_at timestamptz
);
create unique index pending_appeal_idx on private.appeals(restriction_id) where status='pending';
create table private.obligations (
 id uuid primary key default gen_random_uuid(), consumer_id uuid not null references private.profiles(id), provider_id uuid references private.profiles(id),
 booking_id uuid unique references private.bookings(id), restriction_id uuid unique references private.restrictions(id),
 purpose text not null check(purpose in ('service','fine')), amount_minor bigint not null check(amount_minor>0),
 currency text not null default 'PKR' check(currency='PKR'), fee_basis_points integer not null check(fee_basis_points between 0 and 10000),
 payment_mode text not null default 'direct' check(payment_mode in ('direct','gateway')),
 consumer_confirmed boolean, consumer_confirmed_at timestamptz, consumer_confirmed_by uuid references private.profiles(id),
 consumer_payment_note text check(consumer_payment_note is null or length(consumer_payment_note)<=200),
 provider_confirmed boolean, provider_confirmed_at timestamptz, provider_confirmed_by uuid references private.profiles(id),
 provider_payment_note text check(provider_payment_note is null or length(provider_payment_note)<=200),
 admin_resolution text check(admin_resolution is null or admin_resolution in ('paid_verified','unpaid')),
 admin_resolution_reason text check(admin_resolution_reason is null or length(admin_resolution_reason)<=2000),
 admin_resolved_by uuid references private.profiles(id), admin_resolved_at timestamptz,
 status text not null default 'due' check(status in ('due','paid','waived','reversed')), paid_at timestamptz,
 created_at timestamptz not null default now(),
 check((purpose='service' and booking_id is not null and provider_id is not null and restriction_id is null) or
       (purpose='fine' and restriction_id is not null and booking_id is null and provider_id is null and fee_basis_points=0))
);
create table private.payment_attempts (
 id uuid primary key default gen_random_uuid(), obligation_id uuid not null references private.obligations(id),
 consumer_id uuid not null references private.profiles(id), provider text not null check(provider in ('jazzcash','easypaisa')),
 reference text not null unique, amount_minor bigint not null check(amount_minor>0), currency text not null default 'PKR' check(currency='PKR'),
 environment text not null check(environment in ('sandbox','live')),
 status text not null default 'initiated' check(status in ('initiated','pending','unknown','failed','paid','reversed')),
 gateway_transaction_id text, checkout jsonb, evidence_digest text, response_code text, refund_reference text unique,
 refund_state text check(refund_state in ('requested','pending','verified')),
 verified_at timestamptz, reversed_at timestamptz,
 duplicate_charge boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create unique index one_open_payment_idx on private.payment_attempts(obligation_id) where status in ('initiated','pending','unknown');
-- A second actual bank charge is retained as verified but never fulfils the
-- obligation/credits earnings twice. It remains eligible for a real refund.
create unique index one_paid_payment_idx on private.payment_attempts(obligation_id) where status='paid' and not duplicate_charge;
create table private.earnings (
 id uuid primary key default gen_random_uuid(), provider_id uuid not null references private.profiles(id), obligation_id uuid not null unique references private.obligations(id),
 payment_attempt_id uuid not null unique references private.payment_attempts(id), gross_minor bigint not null check(gross_minor>0),
 fee_minor bigint not null check(fee_minor>=0), net_minor bigint not null check(net_minor>=0),
 reversed boolean not null default false, created_at timestamptz not null default now(), check(gross_minor=fee_minor+net_minor)
);
create table private.settlements (
 id uuid primary key default gen_random_uuid(), provider_id uuid not null references private.profiles(id),
 amount_minor bigint not null check(amount_minor>0), gateway_reference text not null unique,
 status text not null check(status in ('pending','settled','failed','reversed')), evidence_digest text not null,
 recorded_by uuid references private.profiles(id), created_at timestamptz not null default now(), settled_at timestamptz
);
create table private.settlement_earnings (settlement_id uuid not null references private.settlements(id), earning_id uuid not null unique references private.earnings(id), primary key(settlement_id,earning_id));
create table private.adjustments (id uuid primary key default gen_random_uuid(), earning_id uuid not null references private.earnings(id),
 amount_minor bigint not null, gateway_reference text not null unique, reason text not null, created_at timestamptz not null default now());
create table private.reviews (
 id uuid primary key default gen_random_uuid(), booking_id uuid not null unique references private.bookings(id),
 consumer_id uuid not null references private.profiles(id), provider_id uuid not null references private.profiles(id),
 rating integer not null check(rating between 1 and 5), body text not null check(length(body) between 3 and 2000),
 published boolean not null default true, created_at timestamptz not null default now()
);
create table private.conversations (
 id uuid primary key default gen_random_uuid(), consumer_id uuid not null references private.profiles(id), provider_id uuid not null references private.profiles(id),
 listing_id uuid references private.listings(id), booking_id uuid unique references private.bookings(id),
 created_at timestamptz not null default now(), check(consumer_id<>provider_id), check(listing_id is not null or booking_id is not null)
);
create table private.messages (
 id uuid primary key default gen_random_uuid(), conversation_id uuid not null references private.conversations(id), sender_id uuid not null references private.profiles(id),
 body text not null check(length(body) between 1 and 4000), hidden boolean not null default false, moderation_version text not null default '1.0',
 created_at timestamptz not null default now()
);
create index messages_thread_idx on private.messages(conversation_id,created_at desc);
create table private.cases (
 id uuid primary key default gen_random_uuid(), reporter_id uuid not null references private.profiles(id),
 entity_type text not null check(entity_type in ('listing','booking','review','message','conversation','payment','completion','account')),
 entity_id uuid not null, category text not null check(length(category) between 2 and 80), explanation text not null check(length(explanation) between 10 and 4000),
 status text not null default 'open' check(status in ('open','investigating','resolved','dismissed')),
 assigned_to uuid references private.profiles(id), resolution text, created_at timestamptz not null default now(), resolved_at timestamptz
);
create table private.case_events (id uuid primary key default gen_random_uuid(), case_id uuid not null references private.cases(id), actor_id uuid references private.profiles(id),
 action text not null, note text not null, created_at timestamptz not null default now());
create table private.files (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references private.profiles(id),
 entity_type text not null check(entity_type in ('provider','listing','appeal','case')), entity_id uuid not null,
 category text not null check(category in ('identity','resource','permission','supporting','photo')),
 path text not null unique, mime_type text not null check(mime_type in ('image/jpeg','image/png','application/pdf')),
 size_bytes integer not null check(size_bytes between 1 and 10485760), sha256 text not null check(length(sha256)=64),
 scan_status text not null check(scan_status in ('clean','rejected')), superseded_at timestamptz, purge_claimed_at timestamptz, removed_at timestamptz, storage_removed_at timestamptz,
 created_at timestamptz not null default now()
);
create table private.aborted_uploads (file_id uuid primary key, aborted_at timestamptz not null default now());
create table private.favourites (user_id uuid not null references private.profiles(id), listing_id uuid not null references private.listings(id), created_at timestamptz not null default now(), primary key(user_id,listing_id));
create table private.data_requests (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id), kind text not null check(kind in ('access','closure')),
 status text not null default 'pending' check(status in ('pending','completed','held')), reason text, disposition jsonb, created_at timestamptz not null default now(), completed_at timestamptz
);
create table private.device_tokens (token text primary key check(length(token) between 10 and 4096), user_id uuid not null references private.profiles(id),
 platform text not null default 'android' check(platform='android'), updated_at timestamptz not null default now());
create table public.pnc_events (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id), kind text not null,
 entity_type text not null, entity_id uuid, title text not null, body text not null, read_at timestamptz, created_at timestamptz not null default now()
);
create index pnc_events_user_idx on public.pnc_events(user_id,created_at desc);
create table private.push_outbox (id uuid primary key default gen_random_uuid(), event_id uuid not null unique references public.pnc_events(id),
 state text not null default 'pending' check(state in ('pending','leased','delivered','skipped','failed')), attempts integer not null default 0,
 delivered_tokens text[] not null default '{}',
 available_at timestamptz not null default now(), lease_until timestamptz, last_error text, created_at timestamptz not null default now());
create table private.reminders (booking_id uuid primary key references private.bookings(id), due_at timestamptz not null, delivered_at timestamptz);
create table private.audit (
 id bigint generated always as identity primary key, actor_id uuid, action text not null, entity_type text not null, entity_id uuid,
 correlation_id uuid not null default gen_random_uuid(), detail jsonb not null default '{}', created_at timestamptz not null default now()
);
create index audit_time_idx on private.audit(created_at desc);
create table private.request_cache (user_id uuid not null references private.profiles(id), request_id uuid not null, action text not null,
 payload_hash text not null, response jsonb not null, created_at timestamptz not null default now(), primary key(user_id,request_id));
create table private.rate_windows (user_id uuid not null, scope text not null, window_at timestamptz not null, count integer not null, primary key(user_id,scope,window_at));
create table private.runtime_config (id boolean primary key default true check(id), environment text not null check(environment in ('sandbox','live')),
 gateway_settlement_approved boolean not null default false, updated_at timestamptz not null default now());
insert into private.runtime_config(id,environment) values(true,'sandbox');

-- Private tables have no client table privileges and remain RLS protected.
do $$ declare t record; begin
 for t in select tablename from pg_tables where schemaname='private' loop
  execute format('alter table private.%I enable row level security', t.tablename);
  execute format('revoke all on private.%I from anon, authenticated, public', t.tablename);
 end loop;
end $$;
alter table public.pnc_events enable row level security;
revoke all on public.pnc_events from anon, authenticated;
grant select on public.pnc_events to authenticated;

create function private.protect_append_only() returns trigger language plpgsql set search_path='' as $$
#variable_conflict use_column
begin
 if current_setting('pnc.retention',true) is distinct from 'on' then raise exception 'IMMUTABLE_RECORD: Historical records cannot be rewritten.'; end if;
 return old;
end $$;
create trigger protect_audit before update or delete on private.audit for each row execute function private.protect_append_only();
create trigger protect_booking_events before update or delete on private.booking_events for each row execute function private.protect_append_only();
create trigger protect_case_events before update or delete on private.case_events for each row execute function private.protect_append_only();
create trigger protect_policy_versions before update or delete on private.policy_versions for each row execute function private.protect_append_only();
create trigger protect_provider_revisions before update or delete on private.provider_application_revisions for each row execute function private.protect_append_only();

create function private.auth_profile_created() returns trigger language plpgsql security definer set search_path='' as $$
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
revoke all on function private.auth_profile_created() from public,anon,authenticated;
create trigger pnc_auth_profile_created after insert on auth.users for each row execute function private.auth_profile_created();

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('pnc-private','pnc-private',false,10485760,array['image/jpeg','image/png','application/pdf']);
-- No authenticated Storage policies are added: the validated files Edge Function
-- uploads with its server credential and returns short-lived authorised URLs.
commit;
