# Acceptance test register

These are the original SRS test groups. **Every complete group remains pending**. Narrow Node component evidence is recorded separately and does not mark any end-to-end group passed. Record exact build, environment, data, role, expected/actual result and linked defects when executing each test.

| Test | Area | Required exercise | Status |
|---|---|---|---|
| TC-01 | Registration and recovery | Exercise valid and invalid sign-up, email verification, login, logout, expiry, rate limiting and recovery token reuse. | Pending |
| TC-02 | Role and ownership isolation | Attempt protected writes, profile access and privilege escalation as unrelated users and suspended accounts. | Pending |
| TC-03 | Provider verification | Submit missing and valid evidence, review all decisions, resubmit and test copied private-file identifiers. | Pending |
| TC-04 | Listing lifecycle | Create each listing type, review revisions, publish, pause and archive; validate prices, capacity and blackouts. | Pending |
| TC-05 | Discovery and directions | Use GPS and denied-permission paths, filters, compatibility, sorting, pagination, private fields and route failure. | Pending |
| TC-06 | Booking terms and history | Validate past and reversed intervals, self-booking, captured price and policy, ownership and timezone consistency. | Pending |
| TC-07 | Reservation race conditions | Run parallel overlapping and adjacent requests, capacity greater than one, shared resources and atomic combined allocation. | Pending |
| TC-08 | Decline and expiry | Advance server time past expiry, decline requests and race expiry with approval; verify released holds and no strikes. | Pending |
| TC-09 | Cancellations | Cancel Pending and Confirmed reservations by each role; retry cancellation and verify release and notifications. | Pending |
| TC-10 | Strikes fine and appeal | Generate three eligible cancellations; test exemptions, completed reset, denied requests, fine verification and approved or rejected appeals. | Pending |
| TC-11 | Service progress | Exercise authorised start, end, completion confirmation, premature transitions and disputed completion without hardware signals. | Pending |
| TC-12 | Payments and fee arithmetic | Run each sandbox gateway and fine purpose; reject forged or mismatched success, verify rounding, receipt privacy and commission snapshots. | Pending |
| TC-13 | Idempotency and reconciliation | Replay callbacks ten times, drop responses and reconcile uncertain attempts; assert one paid obligation and no duplicate credits. | Pending |
| TC-14 | Settlement and reversal | Verify pending versus settled payout, gateway evidence matching and adjusting entries for confirmed refund or reversal. | Pending |
| TC-15 | Reviews | Test eligibility, duplicate and invalid ratings, published aggregates, report handling and moderator visibility changes. | Pending |
| TC-16 | Notifications and themes | Disable push permission, retry event delivery, cancel reminders and test inbox links and all light and dark UI states. | Pending |
| TC-17 | Administration and audit | Exercise queues, report decisions, independent restrictions and policy versioning with protected audit events. | Pending |
| TC-18 | Privacy and retention | Test personal-data request and closure, redacted public responses, accelerated expiry and active evidence holds. | Pending |
| TC-19 | Chat and moderation | Test participant isolation and reconnect; send the accepted contact-blocking corpus and permitted service messages. | Pending |
| TC-20 | Pilot metrics | Export a known fixture for several time periods and compare aggregates while checking sensitive-field exclusion. | Pending |
| TC-21 | Performance and capacity | Measure p50 and p95 under the declared dataset, concurrency and mixed workload; record hardware, network and hosting. | Pending |
| TC-22 | Availability and recovery | Monitor core services, simulate adapter failures and restore backup into isolation; reconcile finance before enabling payout. | Pending |
| TC-23 | Security verification | Test grants, row policies, subscription and object access, secret exposure, unsafe inputs and session revocation. | Pending |
| TC-24 | Usability and accessibility | Run first-time user tasks and inspect contrast, 200 percent text, TalkBack, keyboard access and responsive limits. | Pending |
| TC-25 | Platform and locale | Run the exact Android and browser matrix, install and upgrade, and cross-device currency and local-time cases. | Pending |
| TC-26 | Release readiness | Verify CI, coverage, migration and configuration isolation; close critical and high defects and record approvals. | Pending |

## Execution order

1. Local SQL lint/pgTAP and Dart analysis/unit/widget checks, then a configured debug APK and role/ownership negative tests.
2. Real three-role sandbox journeys, concurrency/failure/reversal/appeal cases and actual merchant certification.
3. Android versions/upgrade, desktop admin browsers, TalkBack/keyboard/text-scale/theme and usability tasks.
4. Capacity/latency, backup restore/retention/monitoring, signed-release inspection and final requirement acceptance.

Do not substitute mocked bank responses for merchant certification, sequential SQL tests for parallel booking evidence, a web build for Android device acceptance or lexical source checks for type analysis.
