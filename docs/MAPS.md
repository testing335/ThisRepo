# Google Maps & Directions Configuration

Park N Charge uses **Google Maps (`google_maps_flutter`)** as the map provider across the guided route discovery flow, location picker, and in-app directions screen, styled with a muted Apple Maps-inspired visual hierarchy tailored to Park N Charge's deep teal, warm off-white, and restrained lime palette while preserving Google's required logo and attribution.

## Required Google Maps Setup

### 1. Create and restrict a Google Maps API key

1. In [Google Cloud Console](https://console.cloud.google.com/), create or select your project and enable billing.
2. Enable **Maps SDK for Android** (and **Maps JavaScript API** if building the web admin/preview target).
3. Create an API key restricted by application and API:
   - **Android restriction**: restrict to package `pk.parkncharge.app` and your debug/release SHA-1 signing certificate fingerprints.
   - **API restriction**: restrict the key to **Maps SDK for Android** only.
   - Never embed server-only keys (such as `GOOGLE_ROUTES_SERVER_KEY` or Supabase service-role credentials) in client builds.

### 2. Configure the build JSON

Copy `app/config.example.json` to an untracked `app/config.json` (or update your build configuration) and provide the public client values:

| Public build value | Required in | Purpose |
|---|---|---|
| `GOOGLE_MAPS_ANDROID_KEY` | Release builds (optional in debug; triggers graceful map-unavailable recovery when blank) | Injected into `AndroidManifest.xml` (`com.google.android.geo.API_KEY`) and exposed to Flutter via `--dart-define-from-file` |
| `GOOGLE_MAPS_WEB_KEY` | Optional (Web builds only) | Public referrer-restricted Maps JavaScript API key for web builds |
| `ROUTING_BASE_URL` | Optional in debug; owned/approved endpoint required in release | OSRM-compatible HTTPS driving route endpoint used for route polylines and turn-by-turn steps |

### 3. How Android injects the key

- `android-overlay/app/src/main/AndroidManifest.xml` declares:
  ```xml
  <meta-data
      android:name="com.google.android.geo.API_KEY"
      android:value="${GOOGLE_MAPS_ANDROID_KEY}" />
  ```
- `android-overlay/app/build.gradle.kts` automatically decodes `GOOGLE_MAPS_ANDROID_KEY` from Flutter's `--dart-define-from-file` / `--dart-define` Gradle property (`dart-defines`), falling back to `-PGOOGLE_MAPS_ANDROID_KEY` or the `GOOGLE_MAPS_ANDROID_KEY` environment variable, and populates `manifestPlaceholders["GOOGLE_MAPS_ANDROID_KEY"]`.

### 4. Build commands

```sh
# Validate public client configuration
python3 scripts/validate-config.py app/config.json debug

# Generate Android scaffold with the Google Maps manifest overlay
bash scripts/bootstrap-android.sh

# Build debug APK with Google Maps enabled
cd app
flutter pub get
flutter build apk --debug --dart-define-from-file=config.json
```

Alternatively, pass the key directly on the command line for local development:

```sh
cd app
flutter run \
  --dart-define-from-file=config.staging.json \
  --dart-define=GOOGLE_MAPS_ANDROID_KEY=YOUR_RESTRICTED_ANDROID_KEY
```

## Map Styling, Attribution, and Failure Recovery

- **Styling**: `MapSettings.googleMapStyleLight` and `MapSettings.googleMapStyleDark` apply muted warm off-white/slate streets, subtle parks, desaturated water, suppressed third-party POI clutter, and high-contrast neighborhood labels.
- **Markers & Bottom Sheet**: Spots appear as compact rounded markers with a downward pointer and an elevated deep-teal + lime selected state. Tapping a marker springs open an iOS-style booking bottom sheet while keeping the map and Google's attribution visible behind/above it (`GoogleMap.padding` adjusts dynamically).
- **Unavailable Maps Recovery**: If `GOOGLE_MAPS_ANDROID_KEY` is omitted in a debug build or Google Play Services / Maps fails to initialize, `PncMap` renders an accessible fallback card with a **Retry map** button while keeping all route spots selectable and bookable via interactive spot pills and the bottom sheet.
- **Denied GPS Recovery**: Foreground GPS is requested only on explicit user action (`Use GPS`). Declining permission shows a clear message and preserves manual area search, coordinate entry, and map picking.
- **Directions & Privacy**: Driving route previews and confirmed-booking directions use `DirectionsRepository` over HTTPS with no Supabase auth credentials sent to routing providers. Confirmed booking directions re-authorize `directions_context` on every request and keep the booked address and access instructions visible even if route calculation fails.
