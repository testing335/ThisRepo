begin;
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
commit;
