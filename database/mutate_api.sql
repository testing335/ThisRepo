begin;
create function private.pnc_mutate(action text, data jsonb, request_id uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.pnc_mutate(p_action text,p_data jsonb,p_request_id uuid) returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_mutate(p_action,p_data,p_request_id) $$;
revoke all on function public.pnc_mutate(text,jsonb,uuid) from public,anon;
grant execute on function public.pnc_mutate(text,jsonb,uuid) to authenticated;
grant execute on function private.pnc_mutate(text,jsonb,uuid) to authenticated;
commit;
