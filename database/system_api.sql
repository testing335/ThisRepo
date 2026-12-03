begin;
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
commit;
