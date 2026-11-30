# Build status — 26 October 2026

Repository synchronization — 29 October 2026: source, current evidence and the feature-gap audit are being published as normal folders. CI now runs directly on the checkout without a ZIP extraction step. Runtime remains version +5; the CI 34 identity below refers to the earlier exact tested archive. Historical archive-layout descriptions below apply to their dated checkpoints. See `FEATURE_STATUS.md` for missing, configuration-blocked and unverified features.

## Maps and refactor checkpoint — version 1.0.0+5

The current source separates booking requests and manual location selection from discovery, adds validated map/routing domain models and a routing data repository, and uses a shared OpenStreetMap canvas for discovery, selection and directions. The Google-only renderer and native API-key placeholder are removed. FYP staging maps work without a Google key; production routing requires an owned or approved endpoint. See `CODE_STANDARDS.md`, `MAPS.md` and the generated `REQUIREMENT_COVERAGE.md`.

CI 34 passed all five jobs: strict Flutter analysis, all **64 Flutter tests**, Android debug and administrator web builds, rules/database checks and signed-out native startup/account-screen smoke on Android API 29 and 36. Local source checks, 22 Node tests and five Python configuration tests also passed. New regressions cover map-pin navigation, denied GPS/manual selection, route authorization and transport failure, coordinate/geometry validation and light/dark layouts at 200% text.

The latest verified staging build is **1.0.0+5**, CI 34: https://github.com/Musa-Ali-7/Park-N-Charge/actions/runs/40280930290. The raw APK is 184,518,609 bytes, SHA-256 `74e2f2fa1399257e359fc2d871898b1265db0ecceed1095dc1704f4aeb0175db`, package `pk.parkncharge.app`, minimum SDK 29 and target SDK 36. The reviewed source archive SHA-256 is `7390a80366d3ef328e983bced731ea6e4359ec53aa7a4ad594aa43861fe62683`. Runtime source has not changed after this verification. The archive contains a pre-build status snapshot; this dated report and the PR handoff supersede that snapshot. Exact evidence is centralized in `verification/current.json`; older reports below are historical snapshots.

The existing staging project was found paused, resumed and verified **ACTIVE_HEALTHY** on 26 October. Read-only checks confirmed four migrations, six ACTIVE Edge Functions, the guarded directions context and no anonymous private-read privilege. The existing leaked-password-protection warning remains; see https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection. Private tables retain their intentional RPC-only access. No credentials, Auth settings, user data or access policies were changed.

## Consumer UI checkpoint — 20 October 2026

That checkpoint was version **1.0.0+4** on `consumer-ui-alignment`, reviewed in draft PR https://github.com/Musa-Ali-7/Park-N-Charge/pull/1. It included the approved consumer-flow styling, compact sticky footer, server-quote review, consent/expiry guards, and an exactly one-hour default slot derived from one clock reading. CI 26 subsequently verified the +4 APK and all five jobs as recorded above.

CI 20 and 22 passed strict Flutter analysis, all 48 unit/widget tests, Android debug and administrator web builds, rules/database checks, and API 29 signed-out native smoke. Those builds are **version +3**, before the exact-hour fix, and must not be represented as the corrected +4 build. CI 22's Android 36 emulator failed before running the app: it had 7,264.08 MB free but required 7,372.80 MB for initial userdata. Increasing the boot timeout did not resolve this disk-space failure. The follow-up removes additional unused preinstalled toolchains only on disposable GitHub-hosted Linux Android runners; no project source, APK, SDK, credentials, database or user-machine data is removed. The emulator's minimum userdata allocation is not bypassed or reduced.

Flutter captures were generated, but have **not been visually inspected** because artifact downloading was rejected by browser security policy. All-screen design acceptance, authenticated device journeys and production release remain pending. See `CONSUMER_UI_ALIGNMENT.md` for scope and the dated handoff for the latest CI outcome.

## Historical checkpoint — 10 October 2026

**A real staging debug Android APK has compiled and is available in the private GitHub repository. The staging backend is deployed. Production release and complete requirement acceptance remain blocked.**

## Current development work (10 October)

10 October continuation: related retention holds now follow booking/completion,
payment, review, account, listing-revision and provider evidence relationships;
resolved cases/appeals use their resolution/review dates. Twenty-five read-only
synthetic PostgreSQL scenarios passed. The retention upgrade is deployed to
staging following explicit owner approval. A guarded migration changed only the
two retention branches of the deployed operational API; read-back verification
confirmed surrounding payment/account logic was preserved exactly, helper
privileges remain private and all three indexes exist. No staging cleanup ran.
The reviewed source and workflow are committed in the private GitHub repository.
Run 10 passed backend checks and strict Flutter analysis but stopped on a missing
runner `rg` dependency and new widget regressions. The setup dependency, booking
filter overflow, fixture auth timer and theme-animation test timing are fixed;
the next CI run will verify them and execute the 29 retention assertions and
concurrency suite. The previous installable APK is unchanged. See
`RETENTION_CHECKPOINT.md` for the exact test boundary and remaining NFR-11 work.

A new source checkpoint replaces the broad green surfaces with neutral light/dark backgrounds, readable matching foregrounds, larger headings, real listing/booking cards, useful empty states and grouped account/preferences/privacy screens. Provider/admin statistics now use cards. Workspace tabs load on demand and preserve state. Status filters reset pagination; empty results hide pagination. Unrated spaces say “No reviews yet”. Forms validate mandatory values and invalid booking intervals. Wallet submission is hidden until the deployed payments Edge reports a configured, approved initiation and inquiry contract. Payment availability does not contact a bank and does not imply merchant certification.

The updated payments Edge was deployed ACTIVE as version 2. Source and Node checks passed locally with **19 tests**. New Flutter screen/navigation/wallet regression cases and 30-connection PostgreSQL booking contention tests are included; their execution is pending the new CI run. No new APK or complete acceptance is claimed until that run finishes. Existing run 9 evidence below refers to the preceding checkpoint.

The source archive now contains the complete reviewed source directly. The repository runner workflow verifies the archive checksum and extracts it; the previous embedded cumulative patch is removed. The workflow inside the source is suitable for an expanded checkout. Generated Android wrapper and dependency locks remain in the resolved-source CI artifact.

Figma retrieval confirmed design-system components and light/dark page names. Screen-page inspection then hit the Starter MCP quota. Completeness of the native Figma screens remains unverified.

## Executed evidence

| Check | Result | Scope / limit |
|---|---|---|
| Backend provision | ACTIVE_HEALTHY | `park-n-charge-staging`, Park N Charge organisation, `ap-south-1`, quoted US$0/month |
| Database migration / indexes | Applied | Actual PostgreSQL 17.11, real server-generated migration history exported |
| PostgreSQL regression tests | **69 passed, 0 failed** | Security, schedules, moderation, booking/cancellation/fine/reversal/duplicate charge, editable fees and quote-policy preservation; transactional fixtures rolled back |
| Edge deployment | Six ACTIVE functions | `payments`, `files`, `routes`, `account`, `notifications`, `settlements`; real partner/HTTP integration tests remain pending |
| Node tests | **18 passed, 0 failed** | Shared rules and adapters; bank transport is mocked in test-only fixtures |
| Node measured coverage | Domain: 100% lines; all loaded backend: 77.17% lines | Existing coverage report excludes most Edge handlers and actual SQL code coverage; it does not satisfy whole-domain NFR-19 |
| Source / XML / script checks | Passed | Imports, RPC refs, lexical delimiters, assets, all 84 coverage references, Edge/shell/Python/XML syntax; not Dart type analysis |
| Flutter analysis | **Passed, no issues** | Real Flutter 3.47.6 / Dart 3.13, `flutter analyze --fatal-infos`, CI run 37902338002 |
| Flutter unit/widget tests | **10 passed, 0 failed** | PKR/time/UUID rules, light/dark core controls at 320/390/720 dp with 200% text, contrast; complete device journeys remain pending |
| Android compilation | **Passed; APK integrity/signature verified and artifact uploaded** | Run 9, 37902338002; real Gradle `assembleDebug`; debug staging package, not a production release |
| Administrator web compilation | **Passed** | Run 9 compiled the real release web bundle with staging configuration; browser acceptance is pending |
| Android native smoke tests | **Passed on API 29 and 36** | Actual integration APK compiled, installed and launched; one account-screen regression case passed on each emulator in light and dark mode; no authenticated role journeys |
| Staging security advisor | 1 WARN; 39 INFO findings | 10 October read-only check: leaked-password protection is disabled; private tables have no direct client policies by design and guarded RPCs own access. Hosted Auth settings and full security acceptance remain pending. |

The new charge-versioning suite first failed due to a stray copied fixture setup line. That line was removed and the complete 16-assertion suite then passed. Follow-up queries confirmed the tests did not leave users or test policy changes behind.

## Defaults now installed

The user authorised provisional settings: **5% provider service fee** and **PKR 200 fine after three qualifying consecutive consumer cancellations**. Administrators can approve later policy versions without changing accepted quotes, existing booked terms or issued fines. See `DEFAULT_CHARGES.md`. Individual listing prices remain provider-entered.

## Android build environment

The owner confirmed switching `Musa-Ali-7/Park-N-Charge` to private, accepting GitHub disabling Advanced Security and uploading the entire source/staging configuration/workflow. The repository is now private. The source snapshot is committed and CI runs actual Flutter, Android and database tooling. Connector writes remain unavailable; the authorised signed-in GitHub interface was used.

Run 9 (`b3493042d639ee91ddcbedb7a42fa5615a007133`) passed Node rules (13s), database lint/regressions (3m 34s), Flutter analysis/tests/Android/web compilation (11m 38s), and native API 29 (11m 50s) / API 36 (13m 45s). The actual Gradle wrapper and dependency lockfile are generated by the pinned official Flutter toolchain. The overlay uses `ApplicationExtension` and `compilerOptions` with Java/Kotlin 17. Earlier SDK, analyzer, patch-size and deprecated DSL failures were corrected without relaxing strict analysis. Tooling still reports Node-action/runtime and future Kotlin/plugin migration warnings; successful compilation is not a warning-free dependency or vulnerability audit.

The repository stores the complete reviewed source archive. The workflow in `.github/workflows/checks.yml` verifies and extracts that archive, creates genuine native scaffolding, resolves dependencies and exports the resulting full source. It is not a conventional expanded Flutter checkout. The APK is under the run's **Artifacts** section as `park-n-charge-staging-debug-apk`; unzip it to obtain `app-debug.apk`. The `flutter-build-evidence` artifact contains the actual `pubspec.lock`, analysis/test logs, coverage and `Park_N_Charge_Resolved_Source.zip` (including database/backend/docs and the generated Android wrapper).

Verified successful build page: https://github.com/Musa-Ali-7/Park-N-Charge/actions/runs/37902338002

Run 9 APK artifact is 84 MB as shown by GitHub, with **artifact ZIP digest** `2e1e941372fc86e8e458af5128ab3d6981c1529f33c2c89b2a053d83fe51bca6`. The **raw APK** is 184,349,018 bytes with SHA-256 `3f2d405a38ea3183cdc4058b833a1706119ebc299435a90bf0e03cc151b8879d`. These are different objects and hashes. Package `pk.parkncharge.app`, version `1.0.0` / build `1`, minimum SDK `29`, target/compile SDK `36`, launch activity `pk.parkncharge.app.MainActivity`. Android `apksigner` verified APK Signature Scheme v2 with one Android Debug signer, certificate SHA-256 `3fed4b1e9f88db9b3c62607fc28a3fb8251468e70397b807c30edd8917bf0ceb`. This is not the owner's production signing identity. Runner-generated debug certificates change; an older staging installation may need uninstalling after preserving needed data before the new build can install.

The `flutter-build-evidence` artifact is 484 KB with ZIP digest `9401a84015880a34769be7567a1ee2c7cce7939a30e24f0a34b65059bbd9473d`. Browser URL security policy rejected artifact downloads in the earlier attempt; it was not bypassed. The owner can download through the verified GitHub Actions page. No local APK attachment is claimed. The run 9 resolved source contains the tested runtime; final dated documentation was updated after that run and is recorded in the repository's cumulative source patch/README.

The native integration smoke test uses the real configured app and secure-storage/preferences plugins; it checks signed-out startup, light/dark theme switching, empty-form validation, signup and password-reset screen navigation. It creates no account and sends no email or payment. One test case passed on each API level; the API 29 runner reported `+1: All tests passed`. These are fresh emulator installation/startup results, not registration/email/recovery integration, production signing, upgrade acceptance or complete authenticated journeys.

Run 8 exposed a real auth UI defect: an old login password-validation error persisted after switching to signup and hid its password guidance. The fix gives each mode a fresh form identity and task-button state, preserves email/name controller text, clears the password and resets consent/visibility state. Regression assertions now cover all three account screens in each theme and confirm stale errors are absent. API 36 previously crashed during concurrent Gradle/emulator activity; run 9 precompiles before emulator startup and stops Gradle daemons, and the same device test now passes. No emulator error was suppressed and no failing signup assertion was weakened.

## Other release gaps

- Real merchant credentials and approved inquiry/refund/settlement contracts; Maps/Routes, Firebase, malware scanner and scheduler configuration remain missing. No real bank endpoint was called or payout initiated.
- The initial administrator must be a real owner-selected, verified account. No demonstration account was retained and no first registrant receives administrator rights automatically. Hosted email/password/MFA settings need verification.
- General retained booking/financial/audit/identity/closed-account expiry/anonymisation and backup-retention acceptance are unfinished. Existing retention covers eligible old messages and superseded files with limited holds.
- Monitoring/alerts, measured load tests, release signing, legal operator/support details, TalkBack/usability/browser/restore evidence and all full requirement acceptance remain pending.
- Figma's Starter MCP quota blocked complete screen-page inspection; full native screen coverage is unverified. The client must still be visually reviewed against approved screens.

Zero complete requirement-acceptance results are claimed. Narrow database regressions are passing evidence, not a substitute for the complete 60 FR/24 NFR acceptance matrix. See `BACKEND_DEPLOYMENT.md`, `REQUIREMENT_COVERAGE.md`, `ACCEPTANCE_TEST_PLAN.md`, `DEPLOYMENT.md` and `RELEASE_GATES.md`.
