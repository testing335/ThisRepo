# Feature status and remaining work

Updated: **3 December 2026**. Source version: **1.0.0+6** (last full 5-job CI baseline: **1.0.0+5**, [CI 34](https://github.com/Musa-Ali-7/Park-N-Charge/actions/runs/40280930290)). This status reflects the current repository implementation, local automated tests, and dated staging evidence without inventing live partner, hosted database, or physical-device acceptance results.

## Current product baseline (`1.0.0+6`)

- **Consumer & Provider UI flows**: MapLibre vector maps with pooled capacity reporting, 11-screen consumer discovery/route/quote/booking flow, and 10-screen provider operations/listings/earnings flow.
- **Direct post-service payments**: Service bookings settle directly between consumer and provider after service completion with independent 7-state participant confirmations (`confirm_direct_payment`) and read-only preservation of historical gateway records (`payment_mode = 'gateway'`).
- **Audit remediation & recheck**: Addressed findings across database schema/RPCs/forward migration (`supabase/migrations/20261202000000_audit_remediation_and_direct_pay.sql`), Edge Functions (`files`, `notifications`, `payments`, `settlements`, `routes`, `account`, `_shared`), Flutter screens, and automated tests.

## Missing or partly implemented

| Feature | Current limitation | Remaining work |
|---|---|---|
| Complete visual acceptance | Consumer, provider, profile, settings, and admin screens are implemented and widget-tested, but full visual acceptance against physical-device screenshots is not signed off. | Run physical-device visual, TalkBack, and 200%-text verification across consumer, provider, and admin roles. |
| Production retention & backup expiry | Housekeeping enforces chat, quote, outbox, event, closed-account anonymisation, and superseded file retention with atomic purge locking and case/appeal legal holds, plus verifiable SHA-256 export metadata for access requests. | Complete live database migration/pgTAP verification, backup-expiry policy alignment, and RPO/RTO restore drills. |
| Automatic provider payouts | Direct post-service payments between consumer and provider are the active service model; historical settlement verification remains read-only and never initiates automatic cash-out. | None required under the direct-payment model; any future gateway payout feature requires approved merchant contracts. |
| Production monitoring & recovery | Protected audit logging with correlation ID propagation across Edge Functions and RPCs is implemented; full alerting and tested backup recovery are not yet established. | Configure monitored worker/error alerts, scheduled cron execution, and verified isolated database restore drills. |

## Implemented in source; blocked by external configuration or live acceptance

| Feature | Current evidence/behavior | Needed before production sign-off |
|---|---|---|
| Hosted database migration & pgTAP suite | Forward migration (`20261202000000_audit_remediation_and_direct_pay.sql`) and 5 pgTAP suites (`database/tests/*.sql`) are committed, including upgrade backfills and direct-payment tests. | Execute `supabase db reset` / `supabase test db` in CI and apply the forward migration to staging with upgrade-path verification. |
| Firebase push & scheduled worker | Worker persists per-device token delivery immediately after each FCM send and isolates push outages from closure/purge jobs; staging config leaves Firebase blank. | Configure real Android Firebase keys, FCM service account, and an authenticated recurring scheduler with live delivery proof. |
| Production malware scanning | Sandbox checks magic bytes/MIME/size; live uploads fail closed when `PNC_FILE_SCANNER_URL` is absent; abort/record serialization prevents orphaned deletes. | Configure a trusted HTTPS scanner/token and verify clean and malicious sample handling. |
| Hosted Auth, email & admin setup | Independent `terms_version` and `privacy_version` checks (`2026-12-02`), TOTP MFA, and server-side role gates are implemented. | Enable Supabase leaked-password protection, verify SMTP/deep-link recovery, and test real owner-controlled admin MFA. |
| Production maps & routing | MapLibre maps, corridor search, and OSRM/Nominatim/Photon adapters work with explicit fallback notices and error states. | Review production tile/routing quotas and privacy terms and verify live GPS/routing on physical Android devices. |
| Release signing & distribution | Cloud Android debug APK builds succeed via GitHub Actions. | Configure private release signing, upgrade testing, and store/release checklists. |

## Executed local evidence and remaining validation

- **Passed locally on `1.0.0+6`**: `flutter analyze --fatal-infos` (0 issues), **84 Flutter tests** (including audit regression tests), **24 Node tests** (`npm test`), **5 Python configuration tests**, Windows & POSIX source/syntax checks (`npm run check`), requirement coverage consistency (`node scripts/requirement-report.mjs --check`), and manifest integrity (`python scripts/verify-repository.py`).
- **Still pending**: live CI/hosted execution of the 5 pgTAP database suites and local Edge integration test, physical-device live maps/GPS/notifications/upgrade acceptance, full authenticated end-to-end journeys, browser matrix, load/p95 targets, and backup restore proof. **Zero of the 84 requirements has formal production acceptance sign-off.**

See [requirements-register.json](requirements-register.json), [REQUIREMENT_COVERAGE.md](REQUIREMENT_COVERAGE.md), [CODE_STANDARDS.md](CODE_STANDARDS.md) and [RELEASE_GATES.md](RELEASE_GATES.md).
