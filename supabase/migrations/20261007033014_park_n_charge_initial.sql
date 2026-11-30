-- Source schema.sql
-- Park N' Charge: reviewable schema source. scripts/deploy-backend.sh creates
-- the migration through the Supabase CLI before applying this source.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists postgis with schema extensions;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table private.profiles (
 id uuid primary key references auth.users(id), display_name text not null check(length(display_name) between 2 and 80),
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
 terms_version text not null default '2026-10-06', privacy_version text not null default '2026-10-06',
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
 permission_description text not null check(length(permission_description) between 10 and 4000),
 status text not null default 'draft' check(status in ('draft','pending','approved','changes_requested','rejected','suspended')),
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
 active boolean not null default false, archived boolean not null default false, approved_revision_id uuid,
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
 entity_type text not null check(entity_type in ('listing','booking','review','message','payment','completion','account')),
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
 scan_status text not null check(scan_status in ('clean','rejected')), superseded_at timestamptz, removed_at timestamptz,
 created_at timestamptz not null default now()
);
create table private.favourites (user_id uuid not null references private.profiles(id), listing_id uuid not null references private.listings(id), created_at timestamptz not null default now(), primary key(user_id,listing_id));
create table private.data_requests (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id), kind text not null check(kind in ('access','closure')),
 status text not null default 'pending' check(status in ('pending','completed','held')), reason text, created_at timestamptz not null default now(), completed_at timestamptz
);
create table private.device_tokens (token text primary key check(length(token) between 10 and 4096), user_id uuid not null references private.profiles(id),
 platform text not null default 'android' check(platform='android'), updated_at timestamptz not null default now());
create table public.pnc_events (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references private.profiles(id), kind text not null,
 entity_type text not null, entity_id uuid, title text not null, body text not null, read_at timestamptz, created_at timestamptz not null default now()
);
create index pnc_events_user_idx on public.pnc_events(user_id,created_at desc);
create table private.push_outbox (id uuid primary key default gen_random_uuid(), event_id uuid not null unique references public.pnc_events(id),
 state text not null default 'pending' check(state in ('pending','leased','delivered','failed')), attempts integer not null default 0,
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
begin
 if new.raw_user_meta_data->>'terms_accepted' is distinct from 'true' or new.raw_user_meta_data->>'terms_version' is distinct from '2026-10-06' then
  raise exception 'TERMS_REQUIRED: Accept the current terms and privacy notice.';
 end if;
 insert into private.profiles(id,display_name,terms_version,privacy_version)
 values(new.id,left(coalesce(nullif(trim(new.raw_user_meta_data->>'display_name'),''),'Consumer'),80),'2026-10-06','2026-10-06');
 insert into private.audit(actor_id,action,entity_type,entity_id,detail) values(new.id,'account.register','account',new.id,jsonb_build_object('terms_version','2026-10-06'));
 return new;
end $$;
revoke all on function private.auth_profile_created() from public,anon,authenticated;
create trigger pnc_auth_profile_created after insert on auth.users for each row execute function private.auth_profile_created();

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('pnc-private','pnc-private',false,10485760,array['image/jpeg','image/png','application/pdf']);
-- No authenticated Storage policies are added: the validated files Edge Function
-- uploads with its server credential and returns short-lived authorised URLs.

-- Source helpers.sql
create function private.require_user() returns uuid language plpgsql stable security definer set search_path='' as $$
#variable_conflict use_column
declare u uuid:=auth.uid(); s text:=auth.jwt()->>'session_id';
begin
 if u is null then raise exception 'AUTH_REQUIRED: Sign in to continue.' using errcode='28000'; end if;
 if not exists(select 1 from auth.users where id=u and email_confirmed_at is not null) then
  raise exception 'EMAIL_NOT_VERIFIED: Verify your email before continuing.' using errcode='28000'; end if;
 if s is null or s !~* '^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$' or
    not exists(select 1 from auth.sessions where id=s::uuid and user_id=u) then
  raise exception 'SESSION_REVOKED: Sign in again.' using errcode='28000'; end if;
 if not exists(select 1 from private.profiles where id=u and account_state='active') then
  raise exception 'ACCOUNT_CLOSED: This account no longer permits new activity.' using errcode='28000'; end if;
 return u;
end $$;
create function private.is_active_viewer() returns boolean language plpgsql stable security definer set search_path='' as $$
#variable_conflict use_column
begin perform private.require_user(); return true; exception when others then return false; end $$;
create function private.is_admin(u uuid) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from private.admin_roles where user_id=u)
$$;
create function private.require_admin() returns uuid language plpgsql stable security definer set search_path='' as $$
#variable_conflict use_column
declare u uuid:=private.require_user();
begin
 if not private.is_admin(u) then raise exception 'FORBIDDEN: Administrator access is required.' using errcode='42501'; end if;
 if auth.jwt()->>'aal' is distinct from 'aal2' then raise exception 'MFA_REQUIRED: Verify your administrator authenticator code.' using errcode='42501'; end if;
 return u;
end $$;
create function private.require_new_activity(u uuid) returns void language plpgsql stable set search_path='' as $$
#variable_conflict use_column
begin
 if exists(select 1 from private.restrictions where user_id=u and active and reason in ('cancellation','suspension')) then
  raise exception 'BOOKING_RESTRICTED: Resolve your active restriction before making a new booking.'; end if;
end $$;
create function private.restore_due_fine_restriction(u uuid) returns void language plpgsql set search_path='' as $$
#variable_conflict use_column
declare target uuid;
begin
 if not exists(select 1 from private.restrictions where user_id=u and active and reason='cancellation') then
  select r.id into target from private.restrictions r join private.obligations o on o.restriction_id=r.id
   where r.user_id=u and r.reason='cancellation' and not r.active and o.status='due' order by r.created_at limit 1 for update of r;
  if target is not null then update private.restrictions set active=true,cleared_at=null,cleared_by=null where id=target; end if;
 end if;
end $$;
create function private.require_provider(u uuid) returns void language plpgsql stable set search_path='' as $$
#variable_conflict use_column
begin
 if not exists(select 1 from private.provider_applications where user_id=u and status='approved') or
 exists(select 1 from private.restrictions where user_id=u and active and reason in ('provider_suspension','suspension')) then
  raise exception 'PROVIDER_NOT_APPROVED: Approved provider privileges are required.' using errcode='42501'; end if;
end $$;
create function private.audit_event(u uuid, a text, kind text, target uuid, detail jsonb default '{}', correlation uuid default gen_random_uuid())
returns void language sql set search_path='' as $$
 insert into private.audit(actor_id,action,entity_type,entity_id,detail,correlation_id) values(u,a,kind,target,detail,correlation)
$$;
create function private.notify(u uuid, kind text, entity_type text, entity_id uuid, title text, body text) returns uuid
language plpgsql set search_path='' as $$
#variable_conflict use_column
declare n uuid;
begin
 insert into public.pnc_events(user_id,kind,entity_type,entity_id,title,body) values(u,kind,entity_type,entity_id,title,body) returning id into n;
 insert into private.push_outbox(event_id) values(n); return n;
end $$;
create function private.booking_event(b private.bookings, actor uuid, event text, note text default null) returns void language plpgsql set search_path='' as $$
#variable_conflict use_column
begin
 insert into private.booking_events(booking_id,actor_id,event,reason) values(b.id,actor,event,note);
 perform private.audit_event(actor,'booking.'||event,'booking',b.id,jsonb_build_object('state',b.status));
 perform private.notify(b.consumer_id,'booking','booking',b.id,'Booking updated',replace(initcap(event),'_',' ')||'. Open the booking for details.');
 perform private.notify(b.provider_id,'booking','booking',b.id,'Booking updated',replace(initcap(event),'_',' ')||'. Open the booking for details.');
end $$;
create function private.current_policy() returns private.policy_versions language plpgsql stable set search_path='' as $$
#variable_conflict use_column
declare p private.policy_versions;
begin select * into p from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1;
 if p.id is null then raise exception 'POLICY_NOT_CONFIGURED: The service owner must approve the booking and fee policy first.'; end if; return p;
end $$;
create function private.check_text(v text, minimum integer, maximum integer, field text) returns text language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
begin if v is null or length(trim(v))<minimum or length(trim(v))>maximum then
 raise exception 'INVALID_INPUT: % must contain % to % characters.',field,minimum,maximum; end if; return trim(v); end $$;
create function private.rate_limit(u uuid, scope text, maximum integer) returns void language plpgsql set search_path='' as $$
#variable_conflict use_column
declare n integer;
begin
 insert into private.rate_windows(user_id,scope,window_at,count) values(u,scope,date_trunc('minute',now()),1)
 on conflict(user_id,scope,window_at) do update set count=private.rate_windows.count+1 returning count into n;
 if n>maximum then raise exception 'RATE_LIMIT: Please wait a minute before trying again.'; end if;
end $$;
create function private.peak_occupancy(resource uuid, starts timestamptz, finishes timestamptz, excluded uuid default null)
returns integer language sql stable set search_path='' as $$
 with relevant as (
  select c.* from private.claims c join private.bookings b on b.id=c.booking_id
  where c.resource_id=resource and c.starts_at<finishes and c.ends_at>starts and (excluded is null or b.id<>excluded)
   and (b.status in ('confirmed','checked_in','in_progress','completion_pending') or (b.status='pending' and b.hold_enabled and b.expires_at>now()))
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
create function private.resource_open(resource uuid, starts timestamptz, finishes timestamptz) returns boolean language plpgsql stable set search_path='' as $$
#variable_conflict use_column
declare r private.resources; d date; last_day date; a timestamp; z timestamp; piece_start timestamp; piece_end timestamp;
begin
 if starts>=finishes or finishes-starts>interval '7 days' then return false; end if;
 select * into r from private.resources where id=resource and active; if r.id is null then return false; end if;
 if exists(select 1 from private.blackouts where resource_id=resource and starts_at<finishes and ends_at>starts) then return false; end if;
 a:=starts at time zone 'Asia/Karachi'; z:=finishes at time zone 'Asia/Karachi'; d:=a::date; last_day:=(z-interval '1 microsecond')::date;
 while d<=last_day loop
  piece_start:=greatest(a,d::timestamp); piece_end:=least(z,(d+1)::timestamp);
  if not exists(select 1 from jsonb_array_elements(r.opening) o where (o->>'weekday')::integer=extract(dow from d)::integer
   and d::timestamp+((o->>'start_minute')::integer*interval '1 minute')<=piece_start
   and d::timestamp+((o->>'end_minute')::integer*interval '1 minute')>=piece_end) then return false; end if;
  d:=d+1;
 end loop; return true;
end $$;
create function private.listing_eligible(l private.listings) returns boolean language sql stable set search_path='' as $$
 select l.active and not l.archived and l.approved_revision_id is not null
 and exists(select 1 from private.provider_applications where user_id=l.owner_id and status='approved')
 and exists(select 1 from private.profiles where id=l.owner_id and account_state='active')
 and not exists(select 1 from private.restrictions where user_id=l.owner_id and active and reason in ('suspension','provider_suspension'))
$$;
create function private.validate_interval(l private.listings, revision private.listing_revisions, vehicle private.vehicles, starts timestamptz, finishes timestamptz, excluded uuid default null, policy_id uuid default null)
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
create function private.listing_json(l private.listings) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',l.id,'owner_id',l.owner_id,'active',l.active,'archived',l.archived,'available',private.listing_eligible(l),
 'revision_id',r.id,'version',r.version,'title',r.title,'description',r.description,'service_type',r.service_type,'address',r.address,
 'latitude',extensions.st_y(r.location::extensions.geometry),'longitude',extensions.st_x(r.location::extensions.geometry),
 'vehicle_types',r.vehicle_types,'rate_minor',r.rate_minor,'unit_minutes',r.unit_minutes,
 'provider_name',p.display_name,'rating',coalesce((select round(avg(rating),2) from private.reviews where provider_id=l.owner_id and published),0),
 'review_count',(select count(*) from private.reviews where provider_id=l.owner_id and published),
 'resources',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'label',s.label,'kind',s.kind,'capacity',s.capacity,'connector',s.connector,'power_kw',s.power_kw,'opening',s.opening)) from private.listing_resources q join private.resources s on s.id=q.resource_id where q.revision_id=r.id),'[]'::jsonb),
 'photos',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='listing' and f.entity_id=r.id and f.category='photo' and f.scan_status='clean' and f.removed_at is null and f.superseded_at is null),'[]'::jsonb))
 from private.listing_revisions r join private.profiles p on p.id=l.owner_id where r.id=l.approved_revision_id
$$;
create function private.booking_json(b private.bookings, viewer uuid) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(b)||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=b.consumer_id),
 'provider_name',(select display_name from private.profiles where id=b.provider_id),
 'obligation', (select case when viewer=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end from private.obligations o where o.booking_id=b.id),
 'review',(select to_jsonb(r) from private.reviews r where r.booking_id=b.id),
 'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at) from private.booking_events e where e.booking_id=b.id),'[]'::jsonb))
$$;
create function private.earning_json(e private.earnings) returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(e)||jsonb_build_object('booking_id',o.booking_id,'payment_reference',a.reference,'payment_provider',a.provider,'payment_status',a.status,'currency',a.currency,'environment',a.environment,'verified_at',a.verified_at,'reversed_at',a.reversed_at)
 from private.obligations o join private.payment_attempts a on a.id=e.payment_attempt_id where o.id=e.obligation_id
$$;
create function private.message_blocked(body text) returns boolean language plpgsql immutable set search_path='' as $$
#variable_conflict use_column
declare v text:=lower(normalize(body,NFKC)); digits text;
begin
 v:=translate(v,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789');
 v:=regexp_replace(v,'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]','','g');
 v:=regexp_replace(v,'\m(at)\M','@','g'); v:=regexp_replace(v,'\m(dot)\M','.','g');
 v:=regexp_replace(v,'\mzero\M','0','g');v:=regexp_replace(v,'\mone\M','1','g');v:=regexp_replace(v,'\mtwo\M','2','g');v:=regexp_replace(v,'\mthree\M','3','g');v:=regexp_replace(v,'\mfour\M','4','g');v:=regexp_replace(v,'\mfive\M','5','g');v:=regexp_replace(v,'\msix\M','6','g');v:=regexp_replace(v,'\mseven\M','7','g');v:=regexp_replace(v,'\meight\M','8','g');v:=regexp_replace(v,'\mnine\M','9','g');
 digits:=regexp_replace(v,'[^0-9]','','g');
 return length(digits)>=8 or v~'[a-z0-9._%+-]+[[:space:]]*@[[:space:]]*[a-z0-9.-]+[[:space:]]*\.[[:space:]]*[a-z]{2,}'
 or v~'(https?://|www\.|wa\.me/|t\.me/|@[a-z0-9_]{3,})' or v~'(whatsapp|telegram|instagram|snapchat|facebook|call me|contact me|pay (me )?(direct|outside)|bank transfer|outside (the )?app)';
end $$;
create function private.owns_entity(u uuid, kind text, target uuid) returns boolean language plpgsql stable set search_path='' as $$
#variable_conflict use_column
begin
 case kind
 when 'provider' then return exists(select 1 from private.provider_applications where id=target and user_id=u and status in ('draft','changes_requested','rejected'));
 when 'listing' then return exists(select 1 from private.listing_revisions r join private.listings l on l.id=r.listing_id where r.id=target and l.owner_id=u and r.status in ('draft','changes_requested','rejected'));
 when 'appeal' then return exists(select 1 from private.appeals where id=target and user_id=u and status='pending');
 when 'case' then return exists(select 1 from private.cases where id=target and reporter_id=u and status in ('open','investigating'));
 else return false; end case;
end $$;
create policy pnc_events_owner on public.pnc_events for select to authenticated
using((select auth.uid())=user_id and (select private.is_active_viewer()));
grant usage on schema private to authenticated, service_role;
grant execute on function private.is_active_viewer() to authenticated;
-- Other helper privileges are revoked at the end of the RPC source.

-- Source read_api.sql
create function private.pnc_read(action text, data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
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
  result:=private.listing_json(l)||jsonb_build_object('saved',exists(select 1 from private.favourites where user_id=u and listing_id=l.id),
   'access_summary',(select access_instructions from private.listing_revisions where id=l.approved_revision_id),
   'reviews',coalesce((select jsonb_agg(to_jsonb(x)-'consumer_id'-'booking_id'||jsonb_build_object('consumer_name',(select display_name from private.profiles where id=x.consumer_id))) from (select * from private.reviews where provider_id=l.owner_id and published order by created_at desc limit 20) x),'[]'::jsonb));
 when 'provider_public' then
  if not exists(select 1 from private.provider_applications where user_id=target and status='approved') then raise exception 'PROVIDER_NOT_FOUND: The public provider is unavailable.'; end if;
  select jsonb_build_object('id',p.id,'display_name',p.display_name,'city',p.city,
   'rating',coalesce((select round(avg(rating),2) from private.reviews where provider_id=p.id and published),0),'review_count',(select count(*) from private.reviews where provider_id=p.id and published),
   'listings',coalesce((select jsonb_agg(private.listing_json(l)) from private.listings l where l.owner_id=p.id and private.listing_eligible(l)),'[]'::jsonb)) into result from private.profiles p where p.id=target;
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
  select coalesce(jsonb_agg(to_jsonb(x)-'fee_basis_points'||jsonb_build_object('attempts',coalesce((select jsonb_agg(to_jsonb(a)-'checkout'-'evidence_digest') from private.payment_attempts a where a.obligation_id=x.id),'[]'::jsonb))),'[]'::jsonb) into result
  from (select * from private.obligations where consumer_id=u order by created_at desc limit lim offset off) x;
 when 'payment_context' then
  select to_jsonb(o)||jsonb_build_object('email',(select email from auth.users where id=u),'attempts',coalesce((select jsonb_agg(to_jsonb(a) order by created_at desc) from private.payment_attempts a where a.obligation_id=o.id),'[]'::jsonb)) into result from private.obligations o where o.id=target and o.consumer_id=u;
  if result is null then raise exception 'FORBIDDEN: This payment obligation is not yours.' using errcode='42501'; end if;
 when 'payment_attempt' then
  select to_jsonb(a)-'evidence_digest'-'checkout' into result from private.payment_attempts a where a.id=target and a.consumer_id=u;
  if result is null then raise exception 'FORBIDDEN: This payment attempt is not yours.' using errcode='42501'; end if;
 when 'provider_dashboard' then
  perform private.require_provider(u);
  result:=jsonb_build_object('pending',(select count(*) from private.bookings where provider_id=u and status='pending' and expires_at>now()),'confirmed',(select count(*) from private.bookings where provider_id=u and status='confirmed'),'in_progress',(select count(*) from private.bookings where provider_id=u and status='in_progress'),'completion_pending',(select count(*) from private.bookings where provider_id=u and status='completion_pending'),'published_listings',(select count(*) from private.listings l where l.owner_id=u and private.listing_eligible(l)),'pending_listings',(select count(*) from private.listing_revisions r join private.listings l on l.id=r.listing_id where l.owner_id=u and r.status='pending'));
 when 'earnings_export' then
  result:=jsonb_build_object('entries',coalesce((select jsonb_agg(private.earning_json(e)) from private.earnings e where e.provider_id=u),'[]'::jsonb),'settlements',coalesce((select jsonb_agg(to_jsonb(s)) from private.settlements s where s.provider_id=u),'[]'::jsonb),'adjustments',coalesce((select jsonb_agg(to_jsonb(a)) from private.adjustments a join private.earnings e on e.id=a.earning_id where e.provider_id=u),'[]'::jsonb));
 when 'admin_settlement_context' then
  perform private.require_admin();target:=(data->>'provider_id')::uuid;
  result:=jsonb_build_object('destination',(select to_jsonb(d) from private.provider_payout_destinations d where d.provider_id=target),'earnings',coalesce((select jsonb_agg(private.earning_json(e)) from private.earnings e where e.provider_id=target and not e.reversed and not exists(select 1 from private.settlement_earnings s where s.earning_id=e.id)),'[]'::jsonb));
 when 'earnings' then
  select jsonb_build_object('gross_minor',coalesce(sum(gross_minor) filter(where not reversed),0),'fee_minor',coalesce(sum(fee_minor) filter(where not reversed),0),'net_minor',coalesce(sum(net_minor) filter(where not reversed),0),
   'settled_minor',coalesce((select sum(amount_minor) from private.settlements where provider_id=u and status='settled'),0),
   'entries',coalesce((select jsonb_agg(private.earning_json(x)) from (select * from private.earnings where provider_id=u order by created_at desc limit lim offset off) x),'[]'::jsonb),
   'settlements',coalesce((select jsonb_agg(to_jsonb(s) order by created_at desc) from private.settlements s where s.provider_id=u),'[]'::jsonb)) into result from private.earnings where provider_id=u;
 when 'conversations' then
  select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('other_name',(select display_name from private.profiles where id=case when x.consumer_id=u then x.provider_id else x.consumer_id end),
   'last_message',(select jsonb_build_object('body',case when m.hidden then 'Message restricted' else m.body end,'created_at',m.created_at) from private.messages m where m.conversation_id=x.id order by m.created_at desc limit 1))),'[]'::jsonb) into result
  from (select * from private.conversations where consumer_id=u or provider_id=u order by created_at desc limit lim offset off) x;
 when 'messages' then
  select * into c from private.conversations where id=target and (consumer_id=u or provider_id=u); if c.id is null then raise exception 'FORBIDDEN: This conversation is private.' using errcode='42501'; end if;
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
   'messages',coalesce((select jsonb_agg(to_jsonb(x)) from private.messages x where sender_id=u),'[]'::jsonb));
  perform private.audit_event(u,'account.data_export','account',u);
 when 'admin_dashboard' then
  perform private.require_admin();
  result:=jsonb_build_object('providers',(select count(*) from private.provider_applications where status='pending'),'listings',(select count(*) from private.listing_revisions where status='pending'),
   'appeals',(select count(*) from private.appeals where status='pending'),'cases',(select count(*) from private.cases where status in ('open','investigating')),
   'payments',(select count(*) from private.payment_attempts where status in ('unknown','pending','initiated') and created_at<now()-interval '15 minutes'),
   'active_restrictions',(select count(*) from private.restrictions where active));
 when 'admin_providers' then
  perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'identity_number'-'permission_description'),'[]'::jsonb) into result
  from (select * from private.provider_applications where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_provider' then
  perform private.require_admin(); reason:=private.check_text(data->>'purpose',5,500,'Review purpose');
  select to_jsonb(a)||jsonb_build_object('files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='provider' and f.entity_id=a.id and f.removed_at is null),'[]'::jsonb),
   'revisions',coalesce((select jsonb_agg(to_jsonb(h) order by h.revision) from private.provider_application_revisions h where h.application_id=a.id),'[]'::jsonb)) into result from private.provider_applications a where a.id=target;
  perform private.audit_event(u,'provider.evidence_review','provider',target,jsonb_build_object('purpose',reason));
 when 'admin_listings' then
  perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'location'||jsonb_build_object('owner_name',(select p.display_name from private.listings l join private.profiles p on p.id=l.owner_id where l.id=x.listing_id))),'[]'::jsonb) into result
  from (select * from private.listing_revisions where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_listing' then
  perform private.require_admin(); select to_jsonb(r)-'location'||jsonb_build_object('latitude',extensions.st_y(r.location::extensions.geometry),'longitude',extensions.st_x(r.location::extensions.geometry),
   'resources',(select jsonb_agg(to_jsonb(s)) from private.listing_resources q join private.resources s on s.id=q.resource_id where q.revision_id=r.id),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='listing' and f.entity_id=r.id and f.removed_at is null),'[]'::jsonb)) into result from private.listing_revisions r where r.id=target;
 when 'admin_appeals' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.appeals where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_appeal' then
  perform private.require_admin(); select to_jsonb(a)||jsonb_build_object('restriction',(select to_jsonb(r) from private.restrictions r where r.id=a.restriction_id),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='appeal' and f.entity_id=a.id and f.removed_at is null),'[]'::jsonb)) into result from private.appeals a where a.id=target;
 when 'admin_cases' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'explanation'),'[]'::jsonb) into result from (select * from private.cases where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_case' then
  perform private.require_admin(); reason:=private.check_text(data->>'purpose',5,500,'Review purpose');
  select * into cs from private.cases where id=target; if cs.id is null then raise exception 'CASE_NOT_FOUND: This case is unavailable.'; end if;
  result:=to_jsonb(cs)||jsonb_build_object('events',coalesce((select jsonb_agg(to_jsonb(e) order by created_at) from private.case_events e where case_id=cs.id),'[]'::jsonb),
   'files',coalesce((select jsonb_agg(to_jsonb(f)-'path') from private.files f where f.entity_type='case' and f.entity_id=cs.id and f.removed_at is null),'[]'::jsonb));
  if cs.entity_type='message' then result:=result||jsonb_build_object('reported_message',(select to_jsonb(m) from private.messages m where m.id=cs.entity_id));
  elsif cs.entity_type in ('booking','completion') then select * into b from private.bookings where id=cs.entity_id; result:=result||jsonb_build_object('booking',private.booking_json(b,u));
  elsif cs.entity_type='review' then result:=result||jsonb_build_object('review',(select to_jsonb(r) from private.reviews r where r.id=cs.entity_id));
  elsif cs.entity_type='payment' then result:=result||jsonb_build_object('payment',(select to_jsonb(a)-'checkout' from private.payment_attempts a where a.id=cs.entity_id)); end if;
  perform private.audit_event(u,'case.evidence_review','case',cs.id,jsonb_build_object('purpose',reason));
 when 'admin_restrictions' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('display_name',(select display_name from private.profiles where id=x.user_id))),'[]'::jsonb) into result from (select * from private.restrictions where not(data ? 'active') or active=(data->>'active')::boolean order by created_at desc limit lim offset off) x;
 when 'admin_payments' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)-'checkout'-'evidence_digest'),'[]'::jsonb) into result from (select * from private.payment_attempts where coalesce(data->>'status','all')='all' or status=data->>'status' order by created_at desc limit lim offset off) x;
 when 'admin_payment' then
  perform private.require_admin(); select to_jsonb(a)||jsonb_build_object('obligation',(select to_jsonb(o) from private.obligations o where o.id=a.obligation_id)) into result from private.payment_attempts a where a.id=target;
 when 'admin_policies' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.policy_versions order by revision desc limit lim offset off) x;
 when 'admin_audit' then
  perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.audit a where (coalesce(data->>'action','')='' or a.action ilike '%'||left(data->>'action',100)||'%') and (not(data ? 'entity_id') or entity_id=(data->>'entity_id')::uuid) order by id desc limit lim offset off) x;
 when 'admin_data_requests' then perform private.require_admin(); select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (select * from private.data_requests order by created_at desc limit lim offset off) x;
 when 'admin_users' then
  perform private.require_admin(); select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'display_name',x.display_name,'city',x.city,'account_state',x.account_state,'consecutive_strikes',x.consecutive_strikes,'is_provider',exists(select 1 from private.provider_applications a where a.user_id=x.id and status='approved'))),'[]'::jsonb) into result
  from (select * from private.profiles where coalesce(data->>'name','')='' or display_name ilike '%'||left(data->>'name',80)||'%' order by created_at desc limit lim offset off) x;
 when 'admin_metrics' then
  perform private.require_admin();
  begins:=coalesce((data->>'starts_at')::timestamptz,now()-interval '30 days'); ends:=coalesce((data->>'ends_at')::timestamptz,now());
  if begins>=ends or ends-begins>interval '366 days' then raise exception 'INVALID_INTERVAL: Choose a reporting interval up to one year.'; end if;
  result:=jsonb_build_object('starts_at',begins,'ends_at',ends,'listings_by_type',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select r.service_type k,count(*) n from private.listings l join private.listing_revisions r on r.id=l.approved_revision_id group by r.service_type) x),
   'bookings_by_status',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select status k,count(*) n from private.bookings where created_at>=begins and created_at<ends group by status) x),
   'payments_by_status',(select coalesce(jsonb_object_agg(k,n),'{}'::jsonb) from (select status k,count(*) n from private.payment_attempts where created_at>=begins and created_at<ends group by status) x),
   'paid_service_minor',(select coalesce(sum(amount_minor),0) from private.obligations where purpose='service' and status='paid' and paid_at>=begins and paid_at<ends));
  perform private.audit_event(u,'metrics.export','report',null,jsonb_build_object('starts_at',begins,'ends_at',ends));
 else raise exception 'UNKNOWN_QUERY: Unsupported query.';
 end case;
 return coalesce(result,'null'::jsonb);
end $$;
create function public.pnc_read(p_action text,p_data jsonb default '{}') returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_read(p_action,p_data) $$;
revoke all on function public.pnc_read(text,jsonb) from public,anon;
grant execute on function public.pnc_read(text,jsonb) to authenticated;
grant execute on function private.pnc_read(text,jsonb) to authenticated;

-- Source mutate_api.sql
create function private.pnc_mutate(action text, data jsonb, request_id uuid) returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare u uuid:=private.require_user(); result jsonb; cached private.request_cache; payload_hash text;
 target uuid; a private.provider_applications; l private.listings; rev private.listing_revisions; v private.vehicles; r private.resources;
 q private.quotes; b private.bookings; p private.policy_versions; o private.obligations; attempt private.payment_attempts;
 restriction private.restrictions; appeal private.appeals; c private.conversations; cs private.cases; f private.files;
 begins timestamptz; ends timestamptz; note text; decision text; item jsonb; ids uuid[]; resource uuid; n integer; amount bigint; new_id uuid;
begin
 if request_id is null or jsonb_typeof(data)<>'object' or length(data::text)>65536 then raise exception 'INVALID_REQUEST: Invalid command.'; end if;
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
  if a.id is null then
   insert into private.provider_applications(user_id,legal_name,identity_number,permission_description)
   values(u,private.check_text(data->>'legal_name',2,120,'Legal name'),private.check_text(data->>'identity_number',5,80,'Identity number'),private.check_text(data->>'permission_description',10,4000,'Ownership or permission')) returning id into target;
  else
   insert into private.provider_application_revisions(application_id,revision,snapshot) values(a.id,a.revision,to_jsonb(a)) on conflict(application_id,revision) do nothing;
   target:=a.id; update private.provider_applications set legal_name=private.check_text(data->>'legal_name',2,120,'Legal name'),identity_number=private.check_text(data->>'identity_number',5,80,'Identity number'),permission_description=private.check_text(data->>'permission_description',10,4000,'Ownership or permission'),status='draft',revision=revision+1,updated_at=now() where id=target;
  end if; result:=jsonb_build_object('id',target); perform private.audit_event(u,'provider.draft','provider',target);
 when 'submit_provider' then
  select * into a from private.provider_applications where id=target and user_id=u for update;
  if a.id is null or a.status not in ('draft','changes_requested','rejected') then raise exception 'APPLICATION_LOCKED: Save an editable provider application first.'; end if;
  foreach note in array array['identity','resource','permission'] loop
   if not exists(select 1 from private.files where entity_type='provider' and entity_id=a.id and category=note and scan_status='clean' and removed_at is null and superseded_at is null) then raise exception 'EVIDENCE_REQUIRED: Upload identity, resource and permission evidence before submission.'; end if;
  end loop;
  update private.provider_applications set status='pending',submitted_at=now(),updated_at=now() where id=a.id;
  perform private.audit_event(u,'provider.submitted','provider',a.id); result:=jsonb_build_object('id',a.id,'status','pending');
 when 'provider_decision' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Decision reason'); decision:=data->>'decision';
  if decision not in ('approved','rejected','changes_requested') then raise exception 'INVALID_DECISION: Choose approve, reject or request changes.'; end if;
  select * into a from private.provider_applications where id=target and status in ('pending','suspended') for update;
  if a.id is null then raise exception 'STALE_REVIEW: The application has already been reviewed.'; end if;
  if a.user_id=u then raise exception 'SELF_REVIEW_FORBIDDEN: Another administrator must review your application.' using errcode='42501'; end if;
  update private.provider_applications set status=decision,feedback=note,reviewed_by=u,updated_at=now() where id=a.id;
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
  if decision='approved' then perform private.require_provider(l.owner_id); end if;
  update private.listing_revisions set status=decision,feedback=note,reviewed_by=u where id=rev.id;
  if decision='approved' then update private.listings set approved_revision_id=rev.id,active=not archived,updated_at=now() where id=l.id; end if;
  perform private.audit_event(u,'listing.'||decision,'listing',rev.id,jsonb_build_object('reason',note,'listing_id',l.id));
  perform private.notify(l.owner_id,'verification','listing',l.id,'Listing reviewed',replace(initcap(decision),'_',' ')||'. Open the listing for the reviewer feedback.'); result:=jsonb_build_object('id',rev.id,'status',decision);
 when 'listing_visibility' then
  perform private.require_provider(u); select * into l from private.listings where id=target and owner_id=u for update; if l.id is null then raise exception 'FORBIDDEN: This listing is not yours.' using errcode='42501'; end if;
  if coalesce((data->>'active')::boolean,false) and (l.archived or l.approved_revision_id is null) then raise exception 'LISTING_NOT_APPROVED: Only an approved, unarchived listing can be published.'; end if;
  update private.listings set active=coalesce((data->>'active')::boolean,false),archived=archived or coalesce((data->>'archive')::boolean,false),updated_at=now() where id=l.id;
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
      if p.cancellation_fine_minor is not null then insert into private.obligations(consumer_id,restriction_id,purpose,amount_minor,fee_basis_points) values(u,restriction.id,'fine',p.cancellation_fine_minor,0); end if;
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
   insert into private.cases(reporter_id,entity_type,entity_id,category,explanation) values(u,'completion',b.id,'Completion dispute',private.check_text(data->>'reason',10,4000,'Dispute reason')) returning id into new_id;
   perform private.audit_event(u,'completion.disputed','case',new_id); result:=jsonb_build_object('id',new_id,'booking_id',b.id);
  when 'confirm_completion','resolve_completion' then
   if b.status<>'completion_pending' then raise exception 'INVALID_TRANSITION: Completion must first be reported by the provider.'; end if;
   if action='confirm_completion' and u<>b.consumer_id then raise exception 'FORBIDDEN: The consumer confirms completion.' using errcode='42501'; end if;
   if action='confirm_completion' and exists(select 1 from private.cases where entity_type='completion' and entity_id=b.id and status in ('open','investigating')) then raise exception 'DISPUTE_OPEN: The administrator must resolve the completion dispute.'; end if;
   if action='resolve_completion' then
    note:=private.check_text(data->>'reason',10,2000,'Resolution reason');
    if not exists(select 1 from private.cases where entity_type='completion' and entity_id=b.id and status in ('open','investigating')) then raise exception 'CASE_REQUIRED: Administrative completion needs an open completion case.'; end if;
    update private.cases set status='resolved',resolution=note,resolved_at=now(),assigned_to=u where entity_type='completion' and entity_id=b.id and status in ('open','investigating');
   end if;
   update private.bookings set status='completed',completed_at=now(),updated_at=now() where id=b.id returning * into b;
   insert into private.obligations(consumer_id,provider_id,booking_id,purpose,amount_minor,fee_basis_points) values(b.consumer_id,b.provider_id,b.id,'service',b.amount_minor,p.fee_basis_points) on conflict(booking_id) do nothing;
   update private.profiles set consecutive_strikes=0,strike_reset_at=now(),updated_at=now() where id=b.consumer_id;
   delete from private.reminders where booking_id=b.id;
  end case;
  if action<>'dispute_completion' then perform private.booking_event(b,u,action,note); result:=private.booking_json(b,u); end if;
 when 'submit_appeal' then
  select * into restriction from private.restrictions where id=(data->>'restriction_id')::uuid and user_id=u and active and reason='cancellation' for update;
  if restriction.id is null then raise exception 'RESTRICTION_NOT_FOUND: There is no active cancellation restriction to appeal.'; end if;
  insert into private.appeals(user_id,restriction_id,explanation) values(u,restriction.id,private.check_text(data->>'explanation',10,4000,'Appeal explanation')) returning * into appeal;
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
   insert into private.conversations(consumer_id,provider_id,listing_id,booking_id) values(b.consumer_id,b.provider_id,b.listing_id,b.id) on conflict(booking_id) do update set booking_id=excluded.booking_id returning * into c;
  else
   select * into l from private.listings where id=(data->>'listing_id')::uuid and private.listing_eligible(listings); if l.id is null or l.owner_id=u then raise exception 'LISTING_UNAVAILABLE: Select another provider.'; end if;
   select * into c from private.conversations where consumer_id=u and provider_id=l.owner_id and listing_id=l.id and booking_id is null limit 1;
   if c.id is null then insert into private.conversations(consumer_id,provider_id,listing_id) values(u,l.owner_id,l.id) returning * into c; end if;
  end if; result:=to_jsonb(c);
 when 'send_message' then
  perform private.rate_limit(u,'chat',30); select * into c from private.conversations where id=(data->>'conversation_id')::uuid and (consumer_id=u or provider_id=u);
  if c.id is null then raise exception 'FORBIDDEN: This conversation is private.' using errcode='42501'; end if;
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
  when 'payment' then if not exists(select 1 from private.payment_attempts where id=target and consumer_id=u) then raise exception 'FORBIDDEN: This payment is not yours.' using errcode='42501'; end if;
  when 'account' then if target<>u then raise exception 'FORBIDDEN: Submit your own account issue.' using errcode='42501'; end if;
  else raise exception 'INVALID_ENTITY: Choose a supported report type.'; end case;
  insert into private.cases(reporter_id,entity_type,entity_id,category,explanation) values(u,decision,target,private.check_text(data->>'category',2,80,'Category'),private.check_text(data->>'explanation',10,4000,'Report explanation')) returning * into cs;
  insert into private.case_events(case_id,actor_id,action,note) values(cs.id,u,'submitted','Report submitted.'); perform private.audit_event(u,'case.created','case',cs.id); result:=to_jsonb(cs);
 when 'case_decision' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Case reason'); decision:=data->>'status';
  if decision not in ('investigating','resolved','dismissed') then raise exception 'INVALID_DECISION: Choose investigating, resolved or dismissed.'; end if;
  select * into cs from private.cases where id=target for update; if cs.id is null then raise exception 'CASE_NOT_FOUND: This case is unavailable.'; end if;
  update private.cases set status=decision,assigned_to=u,resolution=note,resolved_at=case when decision in ('resolved','dismissed') then now() else null end where id=cs.id;
  insert into private.case_events(case_id,actor_id,action,note) values(cs.id,u,decision,note); perform private.audit_event(u,'case.'||decision,'case',cs.id,jsonb_build_object('reason',note));
  perform private.notify(cs.reporter_id,'case','case',cs.id,'Report updated','Open your report for the investigation outcome.'); result:=jsonb_build_object('id',cs.id,'status',decision);
 when 'moderate_content' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Moderation reason');
  select * into cs from private.cases where id=(data->>'case_id')::uuid; if cs.id is null or cs.entity_id<>target or cs.entity_type not in ('review','message') then raise exception 'CASE_REQUIRED: Content moderation needs its matching reported case.'; end if;
  if cs.entity_type='review' then update private.reviews set published=not coalesce((data->>'hidden')::boolean,true) where id=target;
  else update private.messages set hidden=coalesce((data->>'hidden')::boolean,true) where id=target; end if;
  perform private.audit_event(u,'content.moderated',cs.entity_type,target,jsonb_build_object('case_id',cs.id,'reason',note,'hidden',coalesce((data->>'hidden')::boolean,true))); result:=jsonb_build_object('id',target);
 when 'suspend_user' then
  perform private.require_admin(); target:=(data->>'user_id')::uuid; note:=private.check_text(data->>'reason',5,2000,'Suspension reason');
  decision:=coalesce(data->>'restriction_type','suspension'); if decision not in ('suspension','provider_suspension') or target=u then raise exception 'INVALID_RESTRICTION: Choose another account and a valid suspension type.'; end if;
  insert into private.restrictions(user_id,reason,explanation,created_by) values(target,decision,note,u) returning * into restriction;
  if decision='provider_suspension' then update private.provider_applications set status='suspended',feedback=note,updated_at=now() where user_id=target; end if;
  perform private.audit_event(u,'restriction.suspend','restriction',restriction.id,jsonb_build_object('reason',note));
  perform private.notify(target,'restriction','restriction',restriction.id,'Account privileges restricted','Open your restrictions for the reason and next steps.'); result:=to_jsonb(restriction);
 when 'clear_suspension' then
  perform private.require_admin(); note:=private.check_text(data->>'reason',5,2000,'Reinstatement reason');
  select * into restriction from private.restrictions where id=target and active and reason in ('suspension','provider_suspension') for update;
  if restriction.id is null then raise exception 'RESTRICTION_NOT_FOUND: Review cancellation restrictions through an appeal.'; end if;
  update private.restrictions set active=false,cleared_at=now(),cleared_by=u where id=restriction.id;
  if restriction.reason='provider_suspension' then update private.provider_applications set status='approved',feedback=note,reviewed_by=u,updated_at=now() where user_id=restriction.user_id; end if;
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
  insert into private.data_requests(user_id,kind) values(u,case when action='request_data' then 'access' else 'closure' end) returning id into target;
  if action='request_closure' then update private.profiles set account_state='closure_requested',updated_at=now() where id=u; update private.listings set active=false where owner_id=u; end if;
  perform private.audit_event(u,'account.'||action,'account',u,jsonb_build_object('request_id',target)); result:=jsonb_build_object('id',target);
 when 'data_request_decision' then
  perform private.require_admin(); decision:=data->>'status'; note:=private.check_text(data->>'reason',5,2000,'Retention decision');
  if decision not in ('held','completed') then raise exception 'INVALID_DECISION: Choose held or completed.'; end if;
  update private.data_requests set status=decision,reason=note,completed_at=case when decision='completed' then now() else null end where id=target;
  if not found then raise exception 'REQUEST_NOT_FOUND: This data request is unavailable.'; end if;
  perform private.audit_event(u,'data_request.'||decision,'data_request',target,jsonb_build_object('reason',note)); result:=jsonb_build_object('id',target);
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
create function public.pnc_mutate(p_action text,p_data jsonb,p_request_id uuid) returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_mutate(p_action,p_data,p_request_id) $$;
revoke all on function public.pnc_mutate(text,jsonb,uuid) from public,anon;
grant execute on function public.pnc_mutate(text,jsonb,uuid) to authenticated;
grant execute on function private.pnc_mutate(text,jsonb,uuid) to authenticated;

-- Source system_api.sql
create function private.pnc_system(action text,data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare result jsonb; a private.payment_attempts; o private.obligations; e private.earnings; r private.restrictions; f private.files;
 p private.policy_versions; b private.bookings; event record; job record; target uuid; fee bigint; n uuid; state text;
begin
 if auth.jwt()->>'role' is distinct from 'service_role' then raise exception 'FORBIDDEN: A server credential is required.' using errcode='42501'; end if;
 if jsonb_typeof(data)<>'object' or length(data::text)>262144 then raise exception 'INVALID_REQUEST: Invalid server operation.'; end if;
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
 when 'record_file' then
  target:=(data->>'file_id')::uuid;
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
  select coalesce(jsonb_agg(to_jsonb(o)||jsonb_build_object('event',to_jsonb(e),'tokens',coalesce((select jsonb_agg(token) from private.device_tokens where user_id=e.user_id),'[]'::jsonb),'push_enabled',p.push_enabled)),'[]'::jsonb) into result
  from leased o join public.pnc_events e on e.id=o.event_id join private.profiles p on p.id=e.user_id;
 when 'finish_push' then
  update private.push_outbox set state=case when data->>'delivered'='true' then 'delivered' when attempts>=5 then 'failed' else 'pending' end,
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
  select * into p from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1;
  if p.id is not null then
   delete from private.messages m where created_at<now()-(p.chat_retention_days*interval '1 day') and not exists(select 1 from private.cases c where c.entity_type='message' and c.entity_id=m.id and (c.status in ('open','investigating') or c.created_at>now()-(p.record_retention_days*interval '1 day')));
  end if;
  result:=jsonb_build_object('completed',true,'at',now());
 when 'files_to_purge' then
  select * into p from private.policy_versions where approved and effective_at<=now() order by effective_at desc,revision desc limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'path',x.path)),'[]'::jsonb) into result from (select f.* from private.files f where f.superseded_at<now()-(coalesce(p.verification_retention_days,90)*interval '1 day') and f.removed_at is null
   and not exists(select 1 from private.cases c where c.entity_id=f.entity_id and c.status in ('open','investigating')) order by f.superseded_at limit 50) x;
 when 'file_purged' then update private.files set removed_at=now() where id=target and superseded_at is not null; result:=jsonb_build_object('removed',true);
 when 'close_account' then
  target:=(data->>'user_id')::uuid;
  if exists(select 1 from private.profiles where id=target and account_state='closed') then return jsonb_build_object('closed',true); end if;
  if not exists(select 1 from private.profiles where id=target and account_state='closure_requested') then raise exception 'CLOSURE_NOT_REQUESTED: Account closure must be requested by the account owner.'; end if;
  delete from private.device_tokens where user_id=target;
  delete from auth.sessions where user_id=target;
  update private.profiles set account_state='closed',updated_at=now() where id=target;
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
create function public.pnc_system(p_action text,p_data jsonb default '{}') returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_system(p_action,p_data) $$;
-- Explicit least privilege. All definer code lives in the non-exposed schema;
-- public entry points run as the caller and have explicit role grants.
revoke execute on all functions in schema private from public,anon,authenticated;
grant execute on function private.is_active_viewer() to authenticated;
grant execute on function private.pnc_read(text,jsonb) to authenticated;
grant execute on function private.pnc_mutate(text,jsonb,uuid) to authenticated;
grant execute on function private.pnc_system(text,jsonb) to service_role;
revoke all on function public.pnc_system(text,jsonb) from public,anon,authenticated;
grant execute on function public.pnc_system(text,jsonb) to service_role;
alter default privileges in schema private revoke execute on functions from public;
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then alter publication supabase_realtime add table public.pnc_events; end if;
end $$;

-- Source default_policy.sql
-- Explicitly authorised provisional business settings, not merchant test data.
-- The owner can change these through the MFA-protected policy workspace.
do $$
declare seeded private.policy_versions;
begin
 if not exists(select 1 from private.policy_versions where approved) then
  insert into private.policy_versions(
   approved,fee_basis_points,cancellation_fine_minor,hold_minutes,holds_enabled,
   reminder_minutes,unpaid_blocks_new,emergency_exemptions,turnaround_minutes,
   verification_retention_days,chat_retention_days,record_retention_days,reason)
  values(true,500,20000,30,true,30,false,true,0,90,180,365,
   'Provisional defaults authorised by the service owner on 2026-10-07. Provider service fee 5 percent; fine PKR 200 after three qualifying consecutive cancellations. Later changes are versioned.')
  returning * into seeded;
  perform private.audit_event(null,'policy.initial_defaults_authorised','policy',seeded.id,
   jsonb_build_object('revision',seeded.revision,'fee_basis_points',500,'cancellation_fine_minor',20000,'approval_source','service-owner instruction 2026-10-07'));
 end if;
end $$;
