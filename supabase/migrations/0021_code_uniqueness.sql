-- Prevent duplicate de-identified codes even when two requests arrive at the
-- same time. Linked referral/case rows may deliberately share a code; an
-- unrelated case may not reuse a referral code for the same intern.

create unique index if not exists cases_intern_case_code_unique
  on cases (intern_profile_id, upper(case_code));

create unique index if not exists referrals_intern_referral_code_unique
  on referrals (intern_profile_id, upper(referral_code));

create or replace function enforce_cross_workflow_code_uniqueness()
returns trigger
language plpgsql
set search_path = public, pg_catalog
as $$
declare
  v_code text;
begin
  if tg_table_name = 'cases' then
    v_code := new.case_code;
  else
    v_code := new.referral_code;
  end if;
  -- Serialise checks for one intern/code pair so concurrent requests cannot
  -- both pass before either row becomes visible.
  perform pg_advisory_xact_lock(hashtextextended(new.intern_profile_id::text || ':' || upper(v_code), 0));

  if tg_table_name = 'cases' then
    if exists (
      select 1 from referrals r
      where r.intern_profile_id = new.intern_profile_id
        and upper(r.referral_code) = upper(new.case_code)
        and (new.referral_id is null or r.id <> new.referral_id)
    ) then
      raise exception 'This code is already used for another referral.' using errcode = '23505';
    end if;
  else
    if exists (
      select 1 from cases c
      where c.intern_profile_id = new.intern_profile_id
        and upper(c.case_code) = upper(new.referral_code)
        and (c.referral_id is null or c.referral_id <> new.id)
    ) then
      raise exception 'This code is already used for another case.' using errcode = '23505';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists cases_cross_code_unique on cases;
create trigger cases_cross_code_unique
before insert or update of intern_profile_id, case_code, referral_id on cases
for each row execute function enforce_cross_workflow_code_uniqueness();

drop trigger if exists referrals_cross_code_unique on referrals;
create trigger referrals_cross_code_unique
before insert or update of intern_profile_id, referral_code on referrals
for each row execute function enforce_cross_workflow_code_uniqueness();

insert into app_schema_version(version) values (21)
on conflict (version) do update set applied_at = now();
