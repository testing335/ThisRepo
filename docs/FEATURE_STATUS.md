# Feature status and remaining work

Audit: **29 October 2026**. Baseline: **1.0.0+5**, [CI 34](https://github.com/Musa-Ali-7/Park-N-Charge/actions/runs/40280930290). This audit reads implementation, supplied staging configuration, dated deployment evidence and executed tests. It does not invent live partner/device/visual acceptance results.

## Missing or partly implemented

| Feature | Current limitation | Remaining work |
|---|---|---|
| Complete Figma UI | Consumer discovery/quote/booking styling is implemented. Saved/Messages retain existing content; full Profile, provider/admin and remaining payment/booking-state alignment is outside that milestone. | Finish remaining screen/state layouts and compare actual renders with approved designs. No all-117-screen claim. |
| General retention/deletion | Eligible old messages and superseded files have cleanup and related-evidence holds. General booking/financial/audit/provider-identity/closed-account expiry/anonymization is incomplete. | Approved retention periods, legal holds, object/derivative handling and backup-expiry acceptance. FR-08/NFR-11 remain partial. |
| Automatic provider payouts | Settlements verifies an existing external transfer against recipient, amount, currency, reference and approved inquiry contract. It does not send money. | Payout initiation has no implementation. Settlement verification must not be presented as automatic cash-out. Any addition depends on the actual agreed merchant arrangement. |
| Production monitoring/recovery | Protected audit and limited redacted logging exist. Complete alerts, availability evidence and tested backup restoration are not established. | Monitored worker/unknown-payment failures, backups/retention, isolated RPO/RTO restoration and financial reconciliation. |

## Implemented but blocked by setup or unverified external services

| Feature | Current evidence/behavior | Needed before claiming it works end to end |
|---|---|---|
| JazzCash/Easypaisa checkout | Adapters and UI exist. Readiness requires approved contracts/credentials; unavailable gateways are not offered as working payment methods. No real merchant success/refund is established. | Approved initiation/inquiry/refund contracts, credentials, sandbox certification, callbacks and reconciliation. Complete paid-booking, paid-fine-clearance and real paid-receipt flows remain unaccepted. |
| Provider settlement confirmation | Verifier refuses missing/unapproved inquiry contracts and mismatched bank evidence. | Actual approved contract/credentials, provider destination approval and real transfer verification. |
| Firebase push | Staging JSON has blank Firebase values; initialization returns without enabling Firebase. **The supplied APK cannot deliver Firebase push.** The durable inbox is separate. | Real Android Firebase configuration, server service account and device opt-in/token/delivery acceptance. |
| Automatic reminders/background jobs | Worker code exists; deploying a function does not schedule it. Recurring delivery has not been verified. | Authenticated scheduler, private cron credential, execution/retry evidence and monitored failures. |
| Production malware scanning | Sandbox allows size/type/magic-byte checks; live uploads fail closed if a scanner is absent. These checks do not establish malware safety. | Trusted HTTPS scanner/token and actual malicious/clean-file tests before production onboarding/evidence acceptance. |
| Hosted email/admin setup | Registration/recovery, TOTP and role gates exist. Actual SMTP, verification/deep-link recovery and a real owner-selected administrator have not passed acceptance. Last security advisor reported leaked-password protection disabled. | Verify hosted Auth/email/redirect/password/rate settings, provision the real verified administrator and exercise MFA. No demo admin or first-registrant promotion. |
| Production maps/directions | Map pins, location selection and OSRM routes are implemented; no Google client key is needed. Public router defaults support light FYP staging use. | Approved production tile/routing arrangements, quotas/privacy review and physical-device live-route checks. Maps are not absent. |
| Production installation | A real staging debug APK exists with a CI debug signer. | Stable private signing, release configuration, upgrade/recovery and store/release acceptance. |

On 29 October the existing `park-n-charge-staging` project was rechecked and reports **ACTIVE_HEALTHY**. This does not certify integrations. No live payment, account creation, privileged-role grant or hosted-configuration change was performed for this audit.

## Source present; full acceptance still pending

Do not label these absent or broken merely because a complete acceptance run is missing:

- Registration/login/logout/recovery, vehicles, profile/preferences, role switching and account/data requests.
- Provider applications/evidence/review, resources, three listing types, schedules/blackouts and revision/approval/publication/pause/archive.
- Search/filter/sort/pagination, favourites, map pins, optional GPS, manual location and authorized directions.
- Quote/consent/expiry guards, provider decisions, conflict prevention, cancellation restrictions/appeals, completion/disputes and versioned fees/policies.
- Chat/contact moderation, ratings/reviews, reports, admin queues, audit/history and controlled exports.

Real consumer/provider/admin journeys, ownership-negative cases across all endpoints, disconnect/retry/relaunch behavior and supported browser tasks still need acceptance. Unverified behavior is not a demonstrated defect; a passing narrow regression is not full feature acceptance.

## Executed evidence and remaining validation

CI 34 passed all five jobs: strict Flutter analysis, **64 Flutter tests**, Android debug/admin web builds, rules/database and signed-out native account/startup smoke on **API 29/36**. Narrow checks include real isolated 30-way booking contention, local Auth/Edge access, consent/quote/expiry/exact-hour behavior, map pins, denied-GPS/manual selection, bounded authorized routing and light/dark 200% text. There are **22 Node tests** and **five Python configuration tests**; source and generated-report consistency checks also pass.

Still unverified: all-screen visual acceptance, real payment/refund/push/scanner integrations, physical-device live maps, full authenticated journeys, upgrades, browser matrix, load/p95/availability targets, backup restore, TalkBack/usability and at least 80% coverage of the complete booking/fee/strike/reconciliation domain. **Zero of the 84 requirements has complete acceptance sign-off.**

## Completion order

1. Finish remaining UI/state layouts and execute complete consumer/provider/admin journeys using real owner-controlled test accounts.
2. Verify Auth/admin setup; activate scanner, scheduler and push with actual approved configuration.
3. Certify merchant contracts and verify charge/refund/fine-clearance/settlement behavior.
4. Complete retention/operations, physical-device/browser/accessibility/load/restore evidence, approved production routing and stable signing.

See [requirements-register.json](requirements-register.json), [REQUIREMENT_COVERAGE.md](REQUIREMENT_COVERAGE.md), [CODE_STANDARDS.md](CODE_STANDARDS.md) and [RELEASE_GATES.md](RELEASE_GATES.md). The existing Auth finding's remediation is documented in [Supabase password security](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).
