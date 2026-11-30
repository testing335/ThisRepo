# Editable initial charges — 7 October 2026

The service owner authorised provisional defaults and later adjustment.

| Setting | Initial value | Effect |
|---|---|---|
| Provider service fee | 5% (500 basis points) | Deducted from verified service-payment earnings; not an additional consumer surcharge |
| Cancellation fine | PKR 200 (20,000 paisa) | Issued after three qualifying consecutive consumer cancellations |
| Pending booking expiry / hold | 30 minutes / enabled | Capacity held while awaiting provider; provider approval is still required |
| Reminder | 30 minutes before a confirmed booking | Durable inbox event, with push only when configured and permitted |

A verified service payment of PKR 1,000 therefore records PKR 50 platform fee and PKR 950 provider net. PKR amounts use exact minor units and half-up fee rounding. No fine is provider income. Provider cancellation, pending-request cancellation/expiry and approved emergency exemptions do not add a qualifying strike. Existing independent suspensions are not cleared by fine payment.

An MFA-verified administrator uses **Operational policy → Create and approve policy version** to change the fee or fine. Changes append a policy version; accepted quotes, existing bookings and issued fines retain their original terms. Individual listing prices remain provider-entered and separately reviewed; this does not impose one parking/charging price on every listing.

The initial approved version is deployed in the staging database. These business settings do not configure or certify JazzCash/Easypaisa merchant accounts, enable live transactions, settle payouts, approve legal notices or satisfy Android release acceptance.
