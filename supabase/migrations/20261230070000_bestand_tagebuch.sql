-- Ausgangsstand der Tagebuch-App. Lief am 30.12.2026 bereits in der Datenbank,
-- liegt hier nur zur Nachvollziehbarkeit.

create schema if not exists private;
revoke all on schema private from public;

create table if not exists private.group_code (
  id   int primary key default 1 check (id = 1),
  code text not null
);

-- Der Code selbst steht absichtlich nicht im Repository, sondern nur in der Datenbank.

-- 2. PRÜFUNG DES CODES ---------------------------------------
-- Die App schickt den Code bei jeder Anfrage im Header
-- "x-group-code" mit (Base64, damit Umlaute funktionieren).

create or replace function public.code_ok()
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  gesendet text;
begin
  gesendet := convert_from(
    decode(current_setting('request.headers', true)::json ->> 'x-group-code', 'base64'),
    'UTF8');
  return coalesce(
    (select g.code = lower(gesendet) from private.group_code g where g.id = 1),
    false);
exception when others then
  return false;
end $$;

revoke all on function public.code_ok() from public;
grant execute on function public.code_ok() to anon, authenticated;

-- 3. TABELLEN ------------------------------------------------

create table if not exists public.settings (
  id              int primary key default 1 check (id = 1),
  challenge_start date check (extract(isodow from challenge_start) = 1)
);
insert into public.settings (id) values (1) on conflict do nothing;

create table if not exists public.participants (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (name = trim(name) and length(name) between 1 and 30),
  created_at timestamptz not null default now()
);
create unique index if not exists participants_name_key
  on public.participants (lower(name));

create table if not exists public.exercises (
  id             uuid primary key default gen_random_uuid(),
  participant_id uuid not null references public.participants on delete cascade,
  name           text not null check (length(trim(name)) between 1 and 60),
  grp            text not null check (grp in ('push', 'pull')),
  extra_weight   boolean not null default false,
  archived       boolean not null default false,
  created_at     timestamptz not null default now()
);
create index if not exists exercises_participant_idx
  on public.exercises (participant_id);

-- entries: [{"exercise_id": "...", "sets": [{"w": 60, "r": 8}, ...]}, ...]
create table if not exists public.sessions (
  id             uuid primary key default gen_random_uuid(),
  participant_id uuid not null references public.participants on delete cascade,
  date           date not null,
  kind           text not null check (kind in ('push', 'pull', 'cardio')),
  entries        jsonb not null default '[]' check (jsonb_typeof(entries) = 'array'),
  minutes        int check (minutes between 1 and 1440),
  note           text check (length(note) <= 200),
  created_at     timestamptz not null default now()
);
create index if not exists sessions_participant_date_idx
  on public.sessions (participant_id, date);
create index if not exists sessions_date_idx
  on public.sessions (date);

-- "Weniger ist besser" gibt es nur für Zeiten. So lässt sich kein
-- Test anlegen, der sinkendes Körpergewicht oder Umfang belohnt.
create table if not exists public.tests (
  id              uuid primary key default gen_random_uuid(),
  name            text not null check (length(trim(name)) between 1 and 60),
  unit            text not null check (unit in ('Wdh.', 'kg', 'm', 's', 'min')),
  lower_is_better boolean not null default false
                  check (not lower_is_better or unit in ('s', 'min')),
  created_at      timestamptz not null default now()
);
create unique index if not exists tests_name_key on public.tests (lower(name));

create table if not exists public.test_values (
  participant_id uuid not null references public.participants on delete cascade,
  test_id        uuid not null references public.tests,
  start_value    numeric not null check (start_value > 0),
  current_value  numeric not null check (current_value >= 0),
  updated_at     timestamptz not null default now(),
  primary key (participant_id, test_id)
);

-- 4. RECHTE --------------------------------------------------
-- Erst alles entziehen, dann nur das Nötige erlauben. Teilnehmer
-- und Übungen lassen sich über die App bewusst nicht löschen.

revoke all on public.settings, public.participants, public.exercises,
              public.sessions, public.tests, public.test_values
  from anon, authenticated;

grant select, update (challenge_start)       on public.settings     to anon;
grant select, insert, update (name)          on public.participants to anon;
grant select, insert, update                 on public.exercises    to anon;
grant select, insert, update, delete         on public.sessions     to anon;
grant select, insert, delete                 on public.tests        to anon;
grant select, insert, update, delete         on public.test_values  to anon;

-- 5. ROW LEVEL SECURITY --------------------------------------
-- Ohne richtigen Gruppencode ist jede Zeile unsichtbar und jedes
-- Schreiben verboten. Mit Code darf man alles, was oben erlaubt ist.

do $$
declare
  t text;
begin
  foreach t in array array['settings', 'participants', 'exercises',
                           'sessions', 'tests', 'test_values']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists gruppe on public.%I', t);
    execute format(
      'create policy gruppe on public.%I for all to anon
         using ((select public.code_ok()))
         with check ((select public.code_ok()))', t);
  end loop;
end $$;

-- Schnittstelle über die neuen Tabellen informieren
notify pgrst, 'reload schema';
