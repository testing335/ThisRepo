begin;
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
create function private.audit_event(u uuid, a text, kind text, target uuid, detail jsonb default '{}', correlation uuid default null)
returns void language sql set search_path='' as $$
 insert into private.audit(actor_id,action,entity_type,entity_id,detail,correlation_id)
 values(u,a,kind,target,detail,coalesce(correlation,nullif(current_setting('pnc.correlation_id',true),'')::uuid,gen_random_uuid()))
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
create function private.booking_chat_active(booking_status text) returns boolean language sql immutable set search_path='' as $$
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
commit;
