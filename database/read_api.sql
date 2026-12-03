begin;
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
create function public.pnc_read(p_action text,p_data jsonb default '{}') returns jsonb language sql security invoker set search_path='' as $$ select private.pnc_read(p_action,p_data) $$;
revoke all on function public.pnc_read(text,jsonb) from public,anon;
grant execute on function public.pnc_read(text,jsonb) to authenticated;
grant execute on function private.pnc_read(text,jsonb) to authenticated;
commit;
