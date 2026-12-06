-- SACAP-only February intake: track induction completion and link planned
-- programme activity directly to the hours it generates.

create table if not exists induction_items (
  id integer generated always as identity primary key,
  code text not null unique,
  title text not null,
  description text,
  sort_order integer not null default 0,
  required boolean not null default true,
  active boolean not null default true
);

create table if not exists induction_completions (
  id integer generated always as identity primary key,
  intern_profile_id integer not null references profiles(id) on delete cascade,
  induction_item_id integer not null references induction_items(id) on delete cascade,
  intern_completed_at timestamptz,
  supervisor_confirmed_at timestamptz,
  supervisor_identity_user_id uuid references auth.users(id) on delete set null,
  unique (intern_profile_id, induction_item_id)
);
create index if not exists idx_induction_completion_intern
  on induction_completions(intern_profile_id, intern_completed_at);

alter table induction_items enable row level security;
alter table induction_completions enable row level security;

alter table profiles add column if not exists approval_status text not null default 'approved'
  check (approval_status in ('pending','approved','rejected'));
alter table profiles add column if not exists induction_override boolean not null default false;

create or replace function public.register_pending_intern()
returns trigger language plpgsql security definer set search_path=public as $$
declare sacap_id integer;
begin
  select id into sacap_id from requirement_profiles where code='sacap-bpsych';
  insert into profiles(identity_user_id,email,display_name,role,active,institution,required_hours,requirement_profile_id,approval_status)
  values(new.id,lower(new.email),coalesce(nullif(new.raw_user_meta_data->>'display_name',''),split_part(new.email,'@',1)),'intern',true,'SACAP',720,sacap_id,'pending')
  on conflict(email) do update set identity_user_id=excluded.identity_user_id;
  return new;
end;
$$;
drop trigger if exists trg_register_pending_intern on auth.users;
create trigger trg_register_pending_intern after insert on auth.users for each row execute function public.register_pending_intern();

create table if not exists induction_days (
  id integer generated always as identity primary key,
  intern_profile_id integer not null references profiles(id) on delete cascade,
  day_number integer not null check (day_number between 1 and 5),
  induction_date date,
  feeling text check (feeling is null or feeling in ('Confident','Settling in','Unsure','Overwhelmed')),
  unclear_topic text,
  question text,
  reflected_at timestamptz,
  supervisor_confirmed_at timestamptz,
  supervisor_identity_user_id uuid references auth.users(id) on delete set null,
  unique(intern_profile_id,day_number)
);
alter table induction_days enable row level security;

create table if not exists programme_events (
  id integer generated always as identity primary key,
  intern_profile_id integer not null references profiles(id) on delete cascade,
  event_type text not null check (event_type in ('Induction','Group supervision','Case conference','Community event','Mid-placement feedback','Final feedback','Other')),
  title text not null,
  event_date date,
  date_confirmed boolean not null default false,
  site text,
  note text,
  component_code text,
  planned_hours numeric check (planned_hours is null or (planned_hours > 0 and planned_hours <= 24)),
  status text not null default 'Planned' check(status in ('Planned','Completed','Cancelled')),
  sort_order integer not null default 0
);
create index if not exists idx_programme_events_intern_date on programme_events(intern_profile_id,event_date);
create unique index if not exists uq_programme_event_template
  on programme_events(intern_profile_id,event_type,title);
alter table programme_events enable row level security;

create table if not exists supervision_sessions (
  id integer generated always as identity primary key,
  intern_profile_id integer not null references profiles(id) on delete cascade,
  session_date date not null,
  session_kind text not null check(session_kind in ('Individual','Group')),
  duration_minutes integer not null check(duration_minutes between 15 and 480),
  note text,
  created_by_identity_user_id uuid references auth.users(id) on delete set null
);
alter table supervision_sessions enable row level security;

create table if not exists supervisor_shoutouts (
  id integer generated always as identity primary key,
  intern_profile_id integer not null references profiles(id) on delete cascade,
  message text not null check(char_length(message) <= 120),
  created_by_identity_user_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table supervisor_shoutouts enable row level security;

create table if not exists resource_handouts (
  id integer generated always as identity primary key,
  topic text not null unique,
  content text,
  updated_by_identity_user_id uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
alter table resource_handouts enable row level security;
insert into resource_handouts(topic) values
 ('Understanding anxiety'),('Managing panic'),('Low mood and depression'),('Sleep hygiene'),
 ('Stress management'),('Grounding after trauma'),('Healthy relationships'),('Setting boundaries'),
 ('Grief and loss'),('Substance-use harm reduction'),('Self-care and burnout'),('Parenting support'),
 ('Problem solving'),('When and how to seek more help')
on conflict(topic) do nothing;

alter table referrals add column if not exists pseudonym text;
alter table referrals add column if not exists age_group text;
alter table referrals add column if not exists language text;
alter table referrals add column if not exists file_number text;
alter table referrals add column if not exists close_reason text;
alter table referrals add column if not exists referred_on_to text;
alter table referrals add column if not exists booked_date date;

alter table encounters add column if not exists outcome text
  check(outcome is null or outcome in ('Attended','No-show','Cancelled'));
alter table encounters add column if not exists detailed_session_type text;
alter table encounters add column if not exists psychometric_test text;
alter table encounters add column if not exists next_step text;
alter table encounters add column if not exists nonattendance_reason text;
alter table encounters add column if not exists topic text;
alter table encounters add column if not exists attendance_band text;

create table if not exists app_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);
alter table app_settings enable row level security;
insert into app_settings(key,value) values ('allow_real_client_names','false'::jsonb)
on conflict(key) do nothing;

insert into induction_items(code,title,description,sort_order) values
  ('welcome','Welcome to the placement','Read the placement overview, roles and first-week expectations.',10),
  ('confidentiality','Confidentiality and POPIA','Confirm that no patient names, ID numbers, contact details, addresses or clinical narrative will be entered in the Hub.',20),
  ('scope','Registered Counsellor scope','Review scope, escalation boundaries and when to ask for supervision.',30),
  ('emergency','Emergency and safeguarding pathways','Review the local risk, safeguarding and emergency escalation process.',40),
  ('hub','How to use the Practicum Hub','Learn how referrals, cases, sessions, activities, hours and reports connect.',50),
  ('referrals','Referral workflow','Understand allocation, acceptance, contact attempts, booking, intake and closure.',60),
  ('records','Record keeping','Review de-identification, factual documentation and approved clinical-record systems.',70),
  ('supervision','Supervision preparation','Learn how to prepare a focused question and record agreed actions.',80),
  ('hours','SACAP hours and evidence','Review the seven SACAP hour categories and how each activity is counted.',90),
  ('readiness','Ready to begin','Confirm that access, placement dates, schedule and supervisor contact details are in place.',100)
on conflict (code) do update set
  title=excluded.title, description=excluded.description,
  sort_order=excluded.sort_order, required=excluded.required, active=true;

create or replace function seed_sacap_programme(p_intern_id integer)
returns void language plpgsql security definer set search_path=public as $$
declare d date;
begin
  select placement_start into d from profiles where id=p_intern_id and role='intern';
  if d is null then return; end if;
  insert into induction_days(intern_profile_id,day_number,induction_date)
  select p_intern_id,n,d+(n-1) from generate_series(1,5) n
  on conflict(intern_profile_id,day_number) do update set induction_date=excluded.induction_date;
  insert into programme_events(intern_profile_id,event_type,title,event_date,date_confirmed,component_code,planned_hours,sort_order)
  values
    (p_intern_id,'Induction','Induction day 1',d,true,'training-supervision',7,10),
    (p_intern_id,'Induction','Induction day 2',d+1,true,'training-supervision',7,20),
    (p_intern_id,'Induction','Induction day 3',d+2,true,'training-supervision',7,30),
    (p_intern_id,'Induction','Induction day 4',d+3,true,'training-supervision',7,40),
    (p_intern_id,'Induction','Induction day 5',d+4,true,'training-supervision',7,50),
    (p_intern_id,'Group supervision','Monthly group supervision 1',d+interval '1 month',false,'training-supervision',2,100),
    (p_intern_id,'Group supervision','Monthly group supervision 2',d+interval '2 months',false,'training-supervision',2,110),
    (p_intern_id,'Case conference','Case conference',d+interval '2 months',false,'training-supervision',2,120),
    (p_intern_id,'Group supervision','Monthly group supervision 3',d+interval '3 months',false,'training-supervision',2,130),
    (p_intern_id,'Mid-placement feedback','Mid-placement feedback',d+interval '3 months',false,'training-supervision',1,140),
    (p_intern_id,'Community event','Community event',d+interval '4 months',false,'psychoeducation-community',6,150),
    (p_intern_id,'Group supervision','Monthly group supervision 4',d+interval '4 months',false,'training-supervision',2,160),
    (p_intern_id,'Group supervision','Monthly group supervision 5',d+interval '5 months',false,'training-supervision',2,170),
    (p_intern_id,'Final feedback','Final feedback',d+interval '6 months',false,'training-supervision',1,180)
  on conflict(intern_profile_id,event_type,title) do nothing;
end;
$$;

do $$ declare r record; begin
  for r in select id from profiles where role='intern' and active loop
    perform seed_sacap_programme(r.id);
  end loop;
end $$;

alter table planned_activities
  add column if not exists component_code text,
  add column if not exists service_type text;

alter table hours
  add column if not exists planned_activity_id integer references planned_activities(id) on delete set null;
alter table hours
  add column if not exists programme_event_id integer references programme_events(id) on delete set null;
create index if not exists idx_hours_planned_activity on hours(planned_activity_id);
create index if not exists idx_hours_programme_event on hours(programme_event_id);

-- The Hub is now intentionally SACAP-only. Existing records are preserved,
-- but all new and active intern placements use the verified SACAP profile.
update profiles p set
  institution='SACAP',
  requirement_profile_id=(select id from requirement_profiles where code='sacap-bpsych'),
  required_hours=720
where p.role='intern' and p.active=true;

create or replace function app_schema_health()
returns jsonb language sql stable security definer set search_path=public,pg_catalog as $$
  with checks(name,present) as (values
    ('induction_items',to_regclass('public.induction_items') is not null),
    ('induction_completions',to_regclass('public.induction_completions') is not null),
    ('resource_handouts',to_regclass('public.resource_handouts') is not null),
    ('planned_activities.component_code',exists(select 1 from information_schema.columns where table_schema='public' and table_name='planned_activities' and column_name='component_code')),
    ('hours.planned_activity_id',exists(select 1 from information_schema.columns where table_schema='public' and table_name='hours' and column_name='planned_activity_id')),
    ('hours.programme_event_id',exists(select 1 from information_schema.columns where table_schema='public' and table_name='hours' and column_name='programme_event_id')),
    ('placement_milestones',to_regclass('public.placement_milestones') is not null),
    ('weekly_appointments',to_regclass('public.weekly_appointments') is not null),
    ('facilities',to_regclass('public.facilities') is not null),
    ('service_statistics',to_regclass('public.service_statistics') is not null),
    ('service_schedule',to_regclass('public.service_schedule') is not null),
    ('referrals.accepted_at',exists(select 1 from information_schema.columns where table_schema='public' and table_name='referrals' and column_name='accepted_at')),
    ('cases.referral_id',exists(select 1 from information_schema.columns where table_schema='public' and table_name='cases' and column_name='referral_id')),
    ('audit_log.reason',exists(select 1 from information_schema.columns where table_schema='public' and table_name='audit_log' and column_name='reason'))
  ), missing as (select coalesce(jsonb_agg(name order by name),'[]'::jsonb) value from checks where not present)
  select jsonb_build_object('ok',jsonb_array_length(missing.value)=0,'missing',missing.value) from missing;
$$;
revoke all on function app_schema_health() from public,anon,authenticated;
grant execute on function app_schema_health() to service_role;

insert into app_schema_version(version) values (22)
on conflict (version) do update set applied_at=now();
