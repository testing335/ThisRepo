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
   terms_version,privacy_version,
   verification_retention_days,chat_retention_days,record_retention_days,reason)
  values(true,0,20000,30,true,30,false,true,0,
   '2026-12-02','2026-12-02',
   90,180,365,
   'Direct-payment baseline authorised on 2026-12-02. Consumers pay providers directly after completion and both confirm independently. Later changes are versioned.')
  returning * into seeded;
  perform private.audit_event(null,'policy.initial_defaults_authorised','policy',seeded.id,
   jsonb_build_object('revision',seeded.revision,'fee_basis_points',500,'cancellation_fine_minor',20000,'approval_source','service-owner instruction 2026-10-07'));
 end if;
end $$;
commit;
