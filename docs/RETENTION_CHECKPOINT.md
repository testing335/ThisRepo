# Retention evidence checkpoint — 10 October 2026

The revised cleanup guard follows message, conversation, booking, completion,
payment, review, account, provider, listing-revision, case and appeal relationships.
An open case preserves related aged evidence. A resolved case or decided appeal
uses its resolution/review timestamp for the retained-record period. Missing
approved policy prevents cleanup. Entity type and UUID are matched together.
Listing photographs map their revision IDs to the parent listing and associated
bookings. Superseded provider identity evidence remains held by related service
disputes. An unrelated pre-booking conversation is not automatically held by
another booking at the same resource.

## Verification

- 25 read-only scenarios passed against actual staging PostgreSQL 17 on 10 October.
  The query bodies from `database/retention.sql` were evaluated with synthetic
  CTE records only. No schema, personal record, storage object or configuration
  changed. Exact queries/results are in `docs/verification/retention-readonly-*`.
- 29 transactional pgTAP assertions are in `database/tests/retention_holds.sql`.
  They additionally exercise the actual housekeeping and file-candidate API,
  privileges and indexes. Execution is pending the corrected CI run; run 10
  stopped during setup because its runner had no `rg` executable.
  The deployed helper privileges, three indexes and exact preservation of
  surrounding API logic passed read-back checks on staging.
- Node rules and source checks are recorded separately. They do not validate
  the database migration, storage deletion or full Android journeys.

## Deployment and remaining scope

The fix was applied to `park-n-charge-staging` after explicit owner approval.
The hosted migration checked the deployed function definition before changing
only its aged-message and superseded-file retention predicates. The payment,
account and settlement branches remained unchanged. No staging cleanup ran.
`scripts/prepare-backend.sh` obtains a real CLI-generated migration filename;
`assemble-retention-upgrade.py` fills it with internal function/index definitions.
Deployment does not call cleanup. Existing schema history is preserved.

General expiry/anonymisation of retained financial, booking, audit, identity and
closed-account data, explicit legal holds, object/derivative cleanup race handling
and backup expiry still require implementation and acceptance. This focused
correction does **not** complete NFR-11 or approve any retention schedule.
