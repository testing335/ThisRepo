# Consumer UI alignment — 20 October 2026

Current verification note — 29 October: CI 26 verified +4, and CI 34 verified +5 with strict analysis, all 64 Flutter tests, Android/web builds, database/rules and signed-out native API 29/36 smoke. Layout, quote, consent and exact-hour regressions passed. All-screen visual acceptance remains pending. Version +5 adds working OSM maps and authorized OSRM directions without a Google key. The dated attempts below are historical records; their pending-run statements do not describe the latest build. See `FEATURE_STATUS.md` and `verification/current.json`.

This milestone covers the approved consumer journey: Explore → listing details → date/time and vehicle → server quote review → pending or confirmed booking, plus five consumer tabs. Original export references: C01–C07, C10–C13, C23–C24 and C33–C35. Native Figma file `msOta43M1hyJ9aqJerw1yH` supplies foundations, listing-card, navigation and footer components; the original exported gallery supplies screen compositions. Native screen pages are absent.

| Area | Implemented changes | Verification for this revision |
|---|---|---|
| Shared styling | Original green palette, Inter, original icons, card/footer geometry, light/dark | Flutter rendering and visual review pending |
| Navigation | Explore, Bookings, Saved, Messages, Profile; lazy state retention | Regression added; run pending |
| Discovery | Compact listing cards, filter sheet, guarded listing photos, real listing details | Populated captures and 200% text checks added; run pending |
| Booking | Separate slot and immutable server-quote review screens, consent and expiry guard | Quote, consent, expiry and duplicate-tap regressions added; run pending |
| Status | Pending/confirmed consumer header and sticky action, existing lifecycle commands retained | Populated captures and 200% text checks added; run pending |

Saved and Messages retain their existing content under the new tabs. Their full Figma layouts, Profile, provider/admin layouts and remaining payment/booking states are outside this milestone. Full alignment of all 117 app screens is not claimed.

No database migration, hosted account mutation or live merchant call is part of this work. Photos use the existing guarded signing endpoint and download validator; absent clean photos have a placeholder. Tests use isolated transport fixtures and bundled photo bytes, not hosted demonstration records. Booking requests send the server quote ID, not a client price. Maps fall back to list browsing when unconfigured. Existing status filters, authorization and payment capabilities remain.

Inter was downloaded from the official `google/fonts` repository (`ofl/inter/Inter[opsz,wght].ttf`) and instantiated with fontTools at optical size 14, weights 400/600/700. The unmodified SIL Open Font License is bundled in `app/assets/fonts/OFL.txt`. Original 24×24 icon SVG paths were extracted unchanged from the user's design gallery and rasterized at 4×; both SVG and PNG sources are retained.

The previous verified runtime is CI run 13: 22 Node tests, 98 local SQL assertions, local Auth/Edge and concurrent booking checks, 28 Flutter tests, strict analysis, Android debug/admin web builds and signed-out API 29/36 smoke checks. These results must not be attributed to this revision. This revision's Flutter analysis, 48 tests, actual rendered screenshots, Android build and native smoke checks await CI.

The local Flutter bootstrap was stopped after automatic approval review rejected it for potential cloud metadata access. Verification uses the existing private GitHub workflow. A later browser upload timeout reset the temporary workspace; the source was restored from the checksum-verified CI 13 evidence and the UI changes reapplied before packaging.

Widget-test screenshots show the real Flutter widgets with controlled fixture records and bundled fonts. They do not establish live signed-in end-to-end acceptance. Live Maps, push delivery, merchant integration, complete role journeys, all-screen visual acceptance and production signing remain pending.

## CI attempt 16

[CI 16](https://github.com/Musa-Ali-7/Park-N-Charge/actions/runs/39056438068) analyzed archive `d3db29c721792912927235be625b4aee30155f2f6f3e8bf5ae31996c34fe927a`. Strict analysis reported only three test-file issues: one unnecessary import and two dynamic-to-String arguments in a date assertion. These were corrected in the saved source after that run. The corrected archive has not completed another CI run: browser upload repeatedly stalled and the final attempt was interrupted. No new screenshot, widget-test pass or staging APK is claimed. The hosted backend was not modified.

## Booking interaction regression

CI 18/19 exposed that a TaskButton Column in a sticky footer consumed the page's available height. The shared button now sizes to its content. Journey tests assert a compact footer and usable scroll viewport, wait for scrolling, tap visible controls, and prove consent was selected before testing the submission/expiry guards. Verification of this correction is pending its own run.

## CI 20 result — 18 October 2026

Archive `10402a1955392ecea4df264b054f4927bd4c4674001532a6bb9dbc1ee9537d8b` passed strict Flutter analysis and all 48 tests. The staging debug APK and administrator web build succeeded. APK: `pk.parkncharge.app` 1.0.0+3, minSdk 29, targetSdk 36; 184,993,106 bytes; SHA256 `559a43907593b6c00dd50298e4cf60809a1ea76297f32e02278ccbd2e378c6ac`. Source/rules and database checks succeeded. API 29 native smoke passed; API 36 timed out before emulator boot.

The follow-up changes only the emulator environment: Ubuntu 24.04 runner, explicit 2048 MB RAM, 6000 MB data partition, and a 600-second boot allowance instead of 300 seconds. Application behavior is unchanged from CI 20. Screenshot artifacts were generated, but visual review is still pending because the browser security policy rejected the artifact download. These captures must not be described as visually reviewed or as live account screenshots.

## Exact default booking interval — version 1.0.0+4

Review found that two independent clock reads could create a default interval just longer than one hour, causing the server's correct ceiling rule to bill an additional unit. The default now starts on a whole UTC minute and derives its end from that same start, exactly one hour later. The quote-handoff regression asserts the exact interval and zero sub-minute precision. No server pricing rule changed. CI concurrency now cancels superseded branch/PR runs so one current source is verified at a time. Verification of version 1.0.0+4 is pending its own run; CI 20's APK remains version 1.0.0+3.

## Android 36 runner diagnosis — 20 October 2026

CI 22 repeated all 48 passing Flutter tests and Android/web builds for version +3. Its Android 36 emulator log revealed the actual pre-app failure: 7,264.08 MB available, 7,372.80 MB needed to create userdata. The 600-second timeout only delayed that error. The runner cleanup now also removes unused preinstalled Swift, Go and PowerShell directories, guarded to GitHub-hosted Linux only, while retaining the Android SDK, Flutter, Java, Python and project artifacts. This is a disk-capacity correction, not a relaxation of test requirements or emulator checks. A new CI run must verify the change and the +4 runtime.
