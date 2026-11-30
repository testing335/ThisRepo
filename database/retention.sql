begin;
-- Follow only evidence relationships, never all records belonging to an account.
-- UUIDs alone are not entity identities: a booking and message may share one.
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
revoke all on function private.retention_context(text,uuid) from public,anon,authenticated;
revoke all on function private.retention_held(text,uuid) from public,anon,authenticated;
create index if not exists cases_retention_entity_idx on private.cases(entity_type,entity_id,status);
create index if not exists files_retention_due_idx on private.files(superseded_at) where removed_at is null;
create index if not exists messages_retention_due_idx on private.messages(created_at);
commit;
