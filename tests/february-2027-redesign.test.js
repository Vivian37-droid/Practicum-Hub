import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';

const app = readFileSync(new URL('../public/app.js', import.meta.url), 'utf8');
const handlers = readFileSync(new URL('../functions/api/_handlers.js', import.meta.url), 'utf8');
const migration = readFileSync(new URL('../supabase/migrations/0022_sacap_induction_programme.sql', import.meta.url), 'utf8');

describe('February 2027 SACAP redesign', () => {
  it('provides confirmed induction, reflections and a supervised override', () => {
    for (const value of ['induction_items','induction_completions','induction_days','supervisor_confirmed_at','induction_override']) expect(migration).toContain(value);
    expect(app).toContain('Daily induction reflections');
    expect(handlers).toContain('Client-session logging is locked');
  });

  it('generates and manages the six-month programme', () => {
    for (const value of ['Induction','Group supervision','Case conference','Community event','Mid-placement feedback','Final feedback']) expect(migration).toContain(value);
    expect(handlers).toContain('seed_sacap_programme');
    expect(app).toContain('date to confirm');
  });

  it('supports the detailed referral-centred daily workflow', () => {
    for (const value of ['pseudonym','age_group','language','file_number','close_reason','referred_on_to']) expect(migration).toContain(value);
    for (const value of ['Attended','No-show','Cancelled','No room available','Psychometric assessment','Risk assessment and safety plan']) expect(app).toContain(value);
  });

  it('keeps the build SACAP-only and hides supervisor competency data from interns', () => {
    expect(handlers).toContain("const institution = 'SACAP'");
    expect(handlers).toContain("result.supervisor_rating = null");
    expect(app).not.toContain('Cornerstone campus');
  });
});
