# Practicum Hub operations and handover

This document is the minimum operational handover for the production Hub. It contains no credentials.

## Account ownership and administrators

Confirm in the Supabase and Cloudflare dashboards at least every six months:

- The projects are owned by the approved Western Cape Government/work account, not a personal account.
- At least two authorised administrators can access each project.
- Multi-factor authentication is enabled for administrators.
- `PROGRAMME_LEAD_EMAILS` contains only current authorised programme leads.
- Departing staff are removed promptly and the handover is recorded.

Repository code cannot verify these account-level facts. Record the date, reviewer and result in the programme governance record.

## Backups and restore test

1. Confirm the Supabase plan's current backup and retention settings in the dashboard.
2. Export the application tables at least monthly and before every schema migration.
3. Store exports only in an approved encrypted work location; never commit them to GitHub.
4. Once per quarter, restore the newest export into a separate non-production Supabase project.
5. Run all migrations, sign in with test accounts, and compare row counts and monthly totals.
6. Record the restore date, person responsible, backup used, result and any corrective action.

Minimum tables: `profiles`, `cases`, `referrals`, `encounters`, `hours`, `supervision_items`, `competency_progress`, `monthly_reports`, `weekly_appointments`, `placement_milestones`, `pilot_feedback`, `audit_log` and requirement configuration tables.

## Release procedure

1. Run `npm ci`, `npm run build`, `npm test` and `npm audit --audit-level=high`.
2. Apply unapplied Supabase migrations in numerical order before deploying application code that requires them.
3. Verify `/api/system-health` as programme lead.
4. Test sign-in with programme-lead and non-production intern accounts.
5. Verify invitation, password reset, referral/session capture, monthly report and placement closure.
6. Keep the previous deployment available for rollback until verification is complete.

## Incident and continuity notes

- Hosting: Cloudflare Pages; production source is `public/` plus `functions/`.
- Authentication/database: Supabase.
- The browser Supabase key is public and used for authentication only. The service-role key must remain a Cloudflare secret.
- If Vivian is unavailable, the second authorised administrator should review deployment logs, Supabase Auth users, `app_schema_version`, `app_schema_health()` and the audit log before changing data.
- Never request, copy or send an intern's password. Use the Hub's invitation or password-reset actions.
