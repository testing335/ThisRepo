# Park N Charge

Flutter Android application for private parking and EV charging in Pakistan, piloted in Lahore. Consumer, provider and administrator code, Supabase APIs, migrations and tests are available as normal source folders. **Development staging build; production release and complete requirement acceptance remain pending.**

Read [FEATURE_STATUS.md](docs/FEATURE_STATUS.md) for missing, blocked and unverified features, and the [84-requirement matrix](docs/REQUIREMENT_COVERAGE.md) for traceability. Full alignment with all 117 approved Figma screens is not claimed.

## Verified app

Version **1.0.0+5** passed [CI 34](https://github.com/Musa-Ali-7/Park-N-Charge/actions/runs/40280930290): strict Flutter analysis, **64 Flutter tests**, rules/database checks, Android debug/admin web builds and signed-out native smoke on **API 29 and 36**. Node has 22 tests; configuration validation has five tests. Native smoke is not a full authenticated journey.

Download **park-n-charge-staging-debug-apk** from that run's Artifacts section and extract `app-debug.apk`. Package `pk.parkncharge.app`; build 5; minimum SDK 29; target SDK 36. Raw APK: 184,518,609 bytes; SHA-256 `74e2f2fa1399257e359fc2d871898b1265db0ecceed1095dc1704f4aeb0175db`. It uses a CI debug signer, not the owner's production signing identity. Preserve needed data before replacing an incompatible older debug installation.

## Source features

- Accounts/recovery, vehicles, preferences, consent, role switching and account/data requests.
- Provider evidence and independent review; parking, charging and combined listings; capacity, schedules, blackouts and versioned prices.
- Guided consumer and provider booking flows (emerald/obsidian light & dark themes) with persisted English / Urdu (`Eng | اردو`) RTL switching, 3-pill profile/settings drawer, and Plan-a-Route corridor stop selection.
- MapLibre (`maplibre: ^0.4.0`) vector map discovery using OpenFreeMap styles (zero API key required), compact price markers, route-planning blue polyline with labelled fallback, optional GPS/manual location entry, and unavailable-map recovery.
- Immutable server quotes with explicit price-change confirmation, pooled resource capacity, booking requests/decisions (`Awaiting provider approval` vs `Confirmed`), server-enforced temporary private booking chat with pagination and message/conversation reporting, completion & coordinated disputes, and post-completion direct payments with independent dual participant confirmations (7-state status model).
- Admin workspace with MFA gate, provider/listing review, account suspension/reinstatement preserving prior verification state, scheduled future policy versions, and period-accurate pilot metrics.
- Private chat/moderation, reviews, reports, durable inbox and optional push worker with per-device retry tracking. Firebase push is disabled in the supplied staging build.
- Light/dark/system themes and an administrator workspace with a web build path.

These features have source implementations; complete live acceptance is still pending. The [feature audit](docs/FEATURE_STATUS.md) explains the limits.

## Build a normal checkout

Use Flutter **3.47.6** (Dart 3.13), Java 21 (required by MapLibre 0.4.0), Android SDK, Node **22.6+ / 24.19.0** and Python 3. Docker and Supabase CLI **2.120.0** are required for isolated database/Edge tests. CI runs directly on this checkout; source ZIP extraction is unnecessary.

```sh
npm test
npm run check
python3 -m unittest discover -s scripts -p '*_test.py'
node scripts/requirement-report.mjs --check
bash scripts/bootstrap-android.sh
cd app
flutter pub get
dart format lib test integration_test
flutter analyze --fatal-infos
flutter test --coverage
flutter build apk --debug --dart-define-from-file=config.staging.json
```

Bootstrap generates the official native scaffold and applies `android-overlay`. Pub resolves dependencies; CI retains the exact lock and generated wrapper in build evidence. No SDK is bundled. Staging JSON contains public client configuration, never service-role credentials. Follow [DEPLOYMENT.md](docs/DEPLOYMENT.md) for database, production configuration and signing.

## Layout

| Path | Purpose |
|---|---|
| `app/lib`, `app/test`, `app/integration_test` | Flutter client, domain/data modules and tests |
| `app/assets` | Original icons, fonts, legal notices and onboarding asset |
| `android-overlay` | Native manifest, application ID, signing/build overlay |
| `database`, `supabase/migrations` | Schema, guarded RPCs, tests and actual migration history |
| `backend/functions` | Payments, files, routes, account, notifications and settlements |
| `backend/contracts` | Unapproved merchant templates; not working gateway configuration |
| `scripts` | Bootstrap, validation, migrations, builds and tests |
| `docs` | Requirements, feature audit, design scope, evidence and release gates |

See [CODE_STANDARDS.md](docs/CODE_STANDARDS.md), [BUILD_STATUS.md](docs/BUILD_STATUS.md), [verification/current.json](docs/verification/current.json) and [RELEASE_GATES.md](docs/RELEASE_GATES.md). Historical evidence retains its original date/version. Repository synchronization and green CI do not constitute production acceptance.
