# Build and deployment runbook

Version 1.0.0+5 passed CI 34: strict Flutter analysis, 64 unit/widget tests, Android debug and administrator web compilation, rules/database checks and signed-out native smoke on API 29/36. The existing staging project was resumed and verified ACTIVE_HEALTHY on 26 October, retaining its four migrations and six active Edge Functions. Complete authenticated journeys, visual acceptance, production signing and real partner configuration remain release gates. See `BACKEND_DEPLOYMENT.md`, `verification/current.json` and `BUILD_STATUS.md` for dated executed evidence.

## 1. Prepare a reproducible checkout

Install official Flutter 3.47.6 (Dart 3.13), Java/JDK 17, an Android SDK accepted by `flutter doctor`, Node 24.19.0, Python 3, Docker and Supabase CLI 2.120.0. SDK installers are not bundled. Run `flutter doctor -v` and record output. Version pins are baselines, not a claim that every dependency combination has compiled.

```sh
npm test
npm run check
bash scripts/bootstrap-android.sh
cd app
flutter pub get
dart format lib test integration_test
flutter analyze --fatal-infos
flutter test --coverage
```

Review the resolved `pubspec.lock` and generated Gradle wrapper/settings before freezing a release. Do not include `.env`, private contracts, key stores, `key.properties` or service credentials. The repository now stores normal source folders; CI checks the actual checkout directly and does not extract a source archive over it. Bootstrap generates the official native scaffold and CI exports `Park_N_Charge_Resolved_Source.zip` in `flutter-build-evidence`, including the exact generated wrapper and dependency lock for that run. Earlier CI runs used a checksum-guarded source ZIP; their hashes remain historical evidence. Use dated `BUILD_STATUS.md` evidence to distinguish compilation from complete acceptance and match an APK to its runtime source.

## 2. Validate the local database before hosting

From the package root:

```sh
bash scripts/prepare-backend.sh
supabase start
supabase db reset
supabase db lint --schema public,private --fail-on error
supabase test db
```

The real hosted migration history is exported in `supabase/migrations`; bootstrap reuses it instead of inventing another initial migration. For a new source-only setup without exported history, `prepare-backend.sh` asks the actual CLI to create the initial filename and assembles seven ordered SQL sources. A marker avoids repeated initial migrations. For later edits, create a new reviewed migration; do not overwrite already deployed history or use initial-source assembly as an upgrade strategy. pgTAP fixtures roll back test-only users/sessions/policies/evidence. Never seed their identities in a live service. The authorised default policy is real operational configuration, not fixture data.

Add database integration cases for completion, appeals, reversal episodes, settlement adjustments and the full retention workflow. Run the specified parallel reservation and performance tests; the sequential pgTAP file is not a concurrency proof.

## 3. Provision and configure staging

The owner selected **Park N Charge** and the creation tool confirmed its **US$0/month** quote. The initial **park-n-charge-staging** project is `sconbubqesqqyggxaghn`, region `ap-south-1`. Its actual migrations/functions are deployed. Do not create a duplicate staging project. Any later production project, plan upgrade, region/data-residency choice or third-party billing needs its own review and approval.

Keep staging and production project references separate. Inspect the generated migration and destination before using:

```sh
PNC_DEPLOY_REVIEWED=yes bash scripts/deploy-backend.sh ACTUAL_PROJECT_REFERENCE
```

Replace the argument with the real 20-character reference. The script deploys `payments`, `files`, `routes`, `account`, `notifications` and `settlements`. Proxy JWT verification is disabled for these functions because payment callbacks and the cron worker are not user sessions. Every protected user endpoint must still pass its custom Auth + RPC checks; never remove those checks when configuring callbacks.

Configure hosted Supabase Auth: confirmed email required; real SMTP with working verification/recovery messages; password minimum 12; rate limits; TOTP enabled; approved recovery redirect `pk.parkncharge.app://login-callback/`. Add the exact HTTPS admin site/recovery routes if enabling web administration, and verify browser recovery separately. The local config script does not prove hosted settings were applied.

Use a verified service-owner account created through the normal registration/consent flow. A trusted database operator may grant its first administrator role in `private.admin_roles` using its actual Auth UUID, then append an audit event with actor/reason. Keep this operation server-side; editable user metadata is never an administrator grant. Enrol TOTP and confirm `aal2` before opening protected admin data. A separate administrator must review any administrator-owned provider/listing submission.

## 4. Configure server-only integrations

Use the names in `backend/.env.example` with the platform's secret management. Supabase supplies its standard built-in project secrets; do not overwrite them with blank examples. Do not print secrets in terminal output, logs, CI artifacts or support messages. Use separate sandbox/live credentials and rotation records.

| Configuration | Required evidence / behavior |
|---|---|
| `PNC_ENVIRONMENT` + database runtime environment | Must agree. Sandbox evidence can never settle a live obligation. |
| JazzCash merchant ID/password/integrity salt/wallet URL | Merchant-approved endpoint and v4.2 signing fields; inquiry/refund mappings require the actual current contract. |
| `EASYPAISA_CONTRACT_JSON` and partner credentials | Actual approved request/response/auth mapping, document digest, exact amount units/statuses and allowlisted HTTPS hosts. The example is deliberately unapproved. |
| `PNC_SETTLEMENT_CONTRACT_JSON` + settlement credentials | Supported Basic-auth inquiry contract, exact recipient/ref/PKR/amount. This code verifies existing transfers; it does not initiate payouts. Different partner authentication requires adapter extension. |
| `PNC_FILE_SCANNER_URL` / token | Trusted scanner, HTTPS and real malware results. Live uploads fail closed without it. |
| `GOOGLE_ROUTES_SERVER_KEY` | Optional legacy server Routes adapter only; unused by the version +5 client map/directions flow. Never bundle this key in Flutter. Production client routing uses its approved `ROUTING_BASE_URL`; see `MAPS.md`. |
| `FCM_SERVICE_ACCOUNT_JSON` | Firebase service account for HTTP v1 delivery; never bundle its private key in Flutter. |
| `PNC_CRON_SECRET` | Strong private scheduler credential; `notifications` checks `x-cron-secret`. |

The gateway allowlists are in the adapter source and must be reviewed against the approved merchant documentation before changing them. Complete sandbox certification and real refund/settlement reconciliation before enabling live payment. A gateway acceptance response or client callback is not payment success.

Using the trusted system RPC, configure the database runtime environment to match the Edge secret. Leave `gateway_settlement_approved=false` until the actual merchant payout arrangement is approved. The owner's provisional **5% provider fee / PKR 200 cancellation fine** are already installed as an approved initial policy. The MFA-protected admin screen appends later changes without rewriting accepted booked terms. Other legal/operational release approvals remain pending.

Schedule HTTPS POST to the deployed `notifications` function every minute with the private `x-cron-secret`. The worker handles expiry/reminders, push leases/retries, unresolved payment notices, eligible superseded-file deletion and unfinished account closure revocation. Connect scheduler failure and payment-overdue events to monitored alerts. Verify one-time events and retries using real test accounts. General record retention still requires implementation and acceptance before release.

## 5. Configure and build Android

For a staging debug build, `app/config.staging.json` contains the real public project URL/publishable key. Version +5 uses OpenStreetMap tiles and the community OSRM endpoint for light FYP staging use, so no Google Maps key is needed. `MAP_TILE_URL_TEMPLATE`, `MAP_TILE_ATTRIBUTION` and `ROUTING_BASE_URL` are optional public client values; see `MAPS.md`. Production preflight requires an owned or approved routing endpoint rather than the community service. Firebase values and production signing remain separate configuration requirements. For release, copy `app/config.example.json` to ignored `app/config.json`, fill real public values and register the actual Android package with Firebase. Service-account and gateway private keys must never enter client configuration.

```sh
bash scripts/build-android.sh debug app/config.staging.json
```

The genuine generated output appears at `app/build/app/outputs/flutter-apk/app-debug.apk`. CI has compiled and uploaded this actual package as `park-n-charge-staging-debug-apk`; see `BUILD_STATUS.md` for the latest verified run and hashes. The artifact is a ZIP: extract `app-debug.apk` before installing. CI verifies the raw APK ZIP integrity, package/version/SDK metadata and Android signing certificate before uploading. Debug builds use runner-generated Android debug certificates, so builds from different runners are not necessarily upgrade-compatible; preserve needed data before uninstalling an earlier staging build. Production releases require a stable private signing identity. Public configuration is compiled into the build; replacing JSON without rebuilding does not reconfigure an installed app.

For the native account-screen regression, compile before booting the emulator to reduce simultaneous Gradle/device resource contention:

```sh
bash scripts/test-android-smoke.sh --prepare
# Start the configured Android emulator (CI checks API 29 and 36).
bash scripts/test-android-smoke.sh
```

This builds the integration entrypoint separately and installs/runs it through Flutter's device test runner. It is not the ordinary downloadable app APK. The test exercises signed-out startup and login/signup/reset navigation in light and dark mode without creating accounts, sending email or calling a bank. It does not replace the complete authenticated consumer/provider/administrator acceptance journeys.

For a signed release, privately create the owner's keystore and `app/android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Preserve and back up the signing identity securely. After every release gate passes:

```sh
PNC_RELEASE_GATES_APPROVED=yes bash scripts/build-android.sh release app/config.json
```

Inspect the signed split-ABI APKs/AAB, permissions, transport, certificate, secrets, crash logs and upgrade behavior. There is no debug-key fallback. App-store publication requires its own authorised store account and release decision.

## 6. Desktop administration and operations

```sh
bash scripts/build-admin-web.sh app/config.json
```

Serve generated `app/build/web` on an approved HTTPS origin. Validate Auth redirects and secure-session behavior in all required browsers. Web push and consumer map behavior are not established by this web scaffold; desktop administration must be independently accepted.

Configure independent backups/PITR and expiry according to the approved plan, measure restore RPO/RTO in an isolated project, then reconcile restored financial records with the gateway. Run synthetic availability probes and the pilot load/accessibility/usability checks. Database rollback is a reviewed forward repair or restored backup with reconciliation, never a blind migration reset against production. Record every package version, deployment, policy revision and acceptance result in a release evidence bundle.
