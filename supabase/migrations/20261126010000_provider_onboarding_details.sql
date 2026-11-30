-- Forward migration: add provider onboarding contact phone and consent/liability tracking.
begin;

alter table private.provider_applications
  add column if not exists phone text check(phone is null or length(phone) between 7 and 30),
  add column if not exists liability_consent boolean not null default false,
  add column if not exists liability_consent_at timestamptz,
  add column if not exists liability_version text;

create or replace function private.booking_chat_active(booking_status text)
returns boolean language sql immutable set search_path='' as $$
 select booking_status in ('confirmed','checked_in','in_progress','completion_pending')
$$;

create or replace function private.conversation_accessible(c private.conversations)
returns boolean language sql stable set search_path='' as $$
 select case
  when c.booking_id is null then true
  else exists(select 1 from private.bookings b where b.id=c.booking_id and private.booking_chat_active(b.status))
 end
$$;

create or replace function private.booking_json(b private.bookings, viewer uuid)
returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(b)||jsonb_build_object(
  'consumer_name',(select display_name from private.profiles where id=b.consumer_id),
  'provider_name',(select display_name from private.profiles where id=b.provider_id),
  'chat_open',private.booking_chat_active(b.status),
  'obligation',(select case when viewer=b.provider_id then to_jsonb(o) else to_jsonb(o)-'fee_basis_points' end from private.obligations o where o.booking_id=b.id),
  'review',(select to_jsonb(r) from private.reviews r where r.booking_id=b.id),
  'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at) from private.booking_events e where e.booking_id=b.id),'[]'::jsonb)
 )
$$;

revoke execute on function private.booking_chat_active(text) from public,anon,authenticated;
revoke execute on function private.conversation_accessible(private.conversations) from public,anon,authenticated;
revoke execute on function private.booking_json(private.bookings,uuid) from public,anon,authenticated;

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
create or replace function public.pnc_read(p_action text,p_data jsonb default '{}') returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_read(p_action,p_data) $$;
revoke all on function public.pnc_read(text,jsonb) from public,anon;
grant execute on function public.pnc_read(text,jsonb) to authenticated;
grant execute on function private.pnc_read(text,jsonb) to authenticated;

create or replace function private.pnc_mutate(action text, data jsonb, request_id uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
  foreach note in array array['identity','resource'] loop
   if not exists(select 1 from private.files where entity_type='provider' and entity_id=a.id and category=note and scan_status='clean' and removed_at is null and superseded_at is null) then raise exception 'EVIDENCE_REQUIRED: Upload both your CNIC photo and a picture of the area before submitting.'; end if;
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
create or replace function public.pnc_mutate(p_action text,p_data jsonb,p_request_id uuid) returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_mutate(p_action,p_data,p_request_id) $$;
revoke all on function public.pnc_mutate(text,jsonb,uuid) from public,anon;
grant execute on function public.pnc_mutate(text,jsonb,uuid) to authenticated;
grant execute on function private.pnc_mutate(text,jsonb,uuid) to authenticated;

commit;

