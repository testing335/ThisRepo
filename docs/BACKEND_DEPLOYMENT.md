# Verified staging deployment — 7 October 2026

The **park-n-charge-staging** project is ACTIVE_HEALTHY in the selected **Park N Charge** organisation, region `ap-south-1` (Mumbai). The project-creation tool quoted **US$0/month** and its required confirmation completed. This quote is not a guarantee about optional paid upgrades, future usage or third-party service costs.

Project reference: `sconbubqesqqyggxaghn`. [Project dashboard](https://supabase.com/dashboard/project/sconbubqesqqyggxaghn).

## What executed

- The initial app migration, pgTAP extension and foreign-key index migration applied successfully to PostgreSQL **17.11**.
- **69 PostgreSQL assertions passed:** 22 security/schedule/contact checks, 31 booking/cancellation/fine/duplicate-charge/reversal checks, and 16 default-charge/version-preservation checks.
- Each fixture ran in a transaction and rolled back. Follow-up queries found one initial policy, 500 basis points / 20,000 paisa, zero remaining test accounts and zero client grants on private tables.
- Six Edge Functions are **ACTIVE, version 1**: `payments`, `files`, `routes`, `account`, `notifications`, `settlements`. Deployment does not establish successful real HTTP/merchant/push/device behavior.
- Server-generated migration identities were exported into `supabase/migrations`; the names/timestamps were returned by the actual migration tool, not invented locally. Bootstrap reuses them.

The checked-in `app/config.staging.json` contains only the actual public project URL/publishable key and empty third-party public options. The key is public by design and cannot grant administrator/service-role access. No server credential or wallet PIN is bundled.

## Advisor review

The security advisor returned only 39 informational **RLS enabled, no policy** findings on private tables. This is intentional deny-by-default: client table grants are revoked, private tables are not exposed, and guarded RPCs provide the authorised operation paths. Do not add permissive table policies merely to remove this informational finding. [Advisor explanation](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy).

The performance advisor's missing-foreign-key-index findings were addressed with covering indexes. Its remaining findings are informational **unused indexes** in an empty/new staging project, not measured evidence of redundant indexes. Retain them until representative load tests justify a change. [Advisor explanation](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index).

These checks are not a full security audit, load test or proof of zero defects. Exact deployment/test/advisor evidence is in `verification/backend-staging.json`.

## Still needed

Flutter compilation/device acceptance; a real service-owner/admin identity and hosted Auth settings verification; merchant-approved JazzCash/Easypaisa inquiry/refund/settlement contracts and credentials; Maps/Routes, Firebase, malware scanner and authenticated scheduler configuration; general retention/monitoring work and every release acceptance gate. The bank and notification adapters have not been certified or exercised against real partner services.
