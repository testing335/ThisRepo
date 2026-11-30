# Park N Charge code standards

These standards implement NFR-19 and preserve the approved SRS behavior. The authoritative scope is the 60 FR and 24 NFR entries in `requirements-register.json`; design geometry and theme references are recorded in `CONSUMER_UI_ALIGNMENT.md` and `design-tokens.json`.

## Responsibility boundaries

- `core/`: domain values and validation independent of map, network and widget APIs. Coordinates must be finite WGS84 values. Money uses integer paisa, persisted times use UTC, and displayed booking times use Pakistan time.
- `data/`: authenticated RPC access, foreground location access and routing transport. Widgets do not decode geometry or build third-party HTTP requests. Requests have bounded duration and response size, and transports are closed.
- `features/`: screen state, user actions and presentation. Discovery, booking requests, location selection and directions have separate modules. Mutable page state must not replace server authorization or accepted transaction snapshots.
- `shared/`: reusable controls and map presentation using the existing theme, typography and icon components. Map SDK types do not leak into domain models.

The map implementation uses the same `PncMap` in discovery, manual selection and directions. `GeoPoint` prevents invalid or absent coordinates silently becoming a pin at zero. `DirectionsRepository` rechecks `directions_context` before each external route request, so the destination is the authorized booking snapshot. Route metrics and geometry are validated before rendering. Both route buttons share an in-flight guard; route steps render lazily.

## Interaction and data integrity

All booking and payment writes continue through the guarded RPC/Edge paths. A client price or route result cannot confirm a booking or payment. Request IDs are preserved for safe retry; duplicate submissions remain guarded. GPS is foreground and requested by a user action, and manual location selection remains available after denial. A map or route failure must preserve listing results and the booked address.

Use existing shared colors, Inter and original icons. Core controls have 48 dp touch targets and text layouts must remain usable at 200% scale. Attribution remains readable and outside clipping/overlay controls. Do not infer road distance from a straight-line search distance or describe scheduled availability as hardware telemetry.

## Dependencies and verification

Direct dependencies are pinned. CI resolves and exports its exact lockfile and generated native wrapper with the build evidence. Run source checks, Python configuration tests, strict Flutter analysis and meaningful domain/widget regressions. Android and web compilation do not establish every requirement's end-to-end acceptance. Existing money, authorization, capacity and lifecycle regressions must continue to pass.

The repository is an expanded checkout. `python3 scripts/verify-repository.py` checks published source/configuration/assets against `docs/verification/repository-manifest.json` before other rules checks. When deliberately changing a covered file, update its SHA-256 in the manifest in the same reviewed commit; add newly published runtime files as well. The manifest is publication integrity evidence, not a substitute for tests. Generated native scaffold and resolved CI dependency outputs are recorded separately. Historical source ZIP hashes identify old build inputs and do not override the current checked-out files.

New map tests isolate public tile and routing services with injected providers/transports. They test interaction, validation, authorization ordering and failures; no CI task scans or prefetches public map tiles. Public community routing is limited to the FYP staging build. Production routing requires an approved endpoint and the associated privacy/availability review.

## Requirement evidence

`requirement-coverage.json` is the machine-readable mapping. `REQUIREMENT_COVERAGE.md` is generated from it to prevent the two drifting. Do not change accepted-requirement counts because code exists or a narrow regression passed. Record build version, exact run, scope, failures and remaining external requirements. Human usability, release signing, merchant certification, actual push delivery and backup/restore acceptance require their own evidence.
