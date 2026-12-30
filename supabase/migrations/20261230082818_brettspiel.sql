-- Brettspiel: ergänzt Tabellen und Spielregeln. Vorhandenes bleibt unverändert,
-- die Tagebuch-App läuft weiter. Alle Schreibzugriffe gehen durch Funktionen.

-- 1. KOPIE DER ALTEN DATEN -----------------------------------
create schema if not exists sicherung_20261230;
revoke all on schema sicherung_20261230 from public;
create table sicherung_20261230.settings     as table public.settings;
create table sicherung_20261230.participants as table public.participants;
create table sicherung_20261230.exercises    as table public.exercises;
create table sicherung_20261230.sessions     as table public.sessions;
create table sicherung_20261230.tests        as table public.tests;
create table sicherung_20261230.test_values  as table public.test_values;

-- 2. EINSTELLUNGEN, alle an einer Stelle ----------------------
-- Jede Runde merkt sich ihre Einstellungen. Änderungen gelten ab der nächsten.
create table public.game_settings (id int primary key default 1 check (id = 1), config jsonb not null);
insert into public.game_settings (config) values ('{
  "fields": 60, "weeks": 12, "max_per_week": 5, "goal_bonus": 1, "streak_len": 4, "streak_bonus": 2,
  "jokers": 2, "task_hours": 48, "delete_hours": 24, "bridge_steps": 2, "dog_days": [2, 4, 7], "dog_warn": 2,
  "special": {"8": "bridge", "20": "bridge", "38": "bridge", "50": "bridge",
              "4": "task", "16": "task", "30": "task", "42": "task",
              "12": "gift", "25": "gift", "34": "gift", "55": "gift"}}');

create table public.tasks (no int primary key, text text not null, easier text not null);
insert into public.tasks values
  (0, '100 Liegestütze an einem Tag', '60 auf den Knien'),
  (1, '200 Kniebeugen an einem Tag', '100 Kniebeugen'),
  (2, '50 Burpees mit Liegestütz und Sprung, so schnell du kannst', '30 ohne Sprung'),
  (3, '5 km am Stück laufen, ohne Gehpause', '5 km im Wechsel aus Laufen und Gehen'),
  (4, '8 Minuten Unterarmstütz an einem Tag, jede Runde mindestens 1 Minute', '4 Minuten, Runden ab 30 Sekunden'),
  (5, '100 Ausfallschritte pro Bein an einem Tag', '50 pro Bein'),
  (6, '15.000 Schritte an einem Tag', '10.000 Schritte'),
  (7, '5 Runden: 20 Kniebeugen, 15 Liegestütze, 10 Burpees', '3 Runden, Liegestütze auf den Knien'),
  (8, '10 Bergsprints von je 20 Sekunden, bergab gehen', '6 zügige Anstiege'),
  (9, 'Tabata: 8-mal 20 Sekunden Sprungkniebeugen, 10 Sekunden Pause, zwei Durchgänge', 'ein Durchgang ohne Sprung'),
  (10, '6 Minuten Wandsitzen an einem Tag, jede Runde mindestens 1 Minute', '3 Minuten, Runden ab 30 Sekunden'),
  (11, '40 Stockwerke Treppen an einem Tag', '20 Stockwerke'),
  (12, '150 Mountain Climber pro Bein, in höchstens 5 Runden', '75 pro Bein'),
  (13, '60 enge Liegestütze an einem Tag', '30 auf den Knien'),
  (14, '20 Minuten Bauch und Rücken ohne längere Pause als 20 Sekunden', '10 Minuten'),
  (15, '40 einbeinige Beckenheber pro Seite', '40 beidbeinig'),
  (16, '100 Sprungkniebeugen an einem Tag', '100 zügige Kniebeugen ohne Sprung'),
  (17, '30 Minuten Dauerlauf vor dem Frühstück', '30 Minuten zügig gehen'),
  (18, '3 Minuten Seitstütz pro Seite, in höchstens 4 Teilen', '90 Sekunden, untere Knie am Boden'),
  (19, '300 Hampelmänner in höchstens 5 Runden', '150 Hampelmänner'),
  (20, 'Leiter: 1 bis 10 Liegestütze und zurück auf 1, das sind 100', 'Leiter bis 6, auf den Knien'),
  (21, '10 Minuten jede volle Minute 10 Burpees', '10 Minuten lang je 5 Burpees'),
  (22, '2 Stunden wandern, mit ordentlich Steigung', '1 Stunde'),
  (23, '60 Pike-Liegestütze (Hüfte hoch) an einem Tag', '30 Stück, Hände erhöht'),
  (24, '8-mal 400 Meter schnell laufen, dazwischen 90 Sekunden Pause', '5-mal 200 Meter');

-- 3. GRUPPE, MITSPIELER, GERÄTE -------------------------------
create table public.groups (
  id uuid primary key default gen_random_uuid(), name text not null, created_at timestamptz not null default now(),
  first_start date check (extract(isodow from first_start) = 1));  -- wird erst mit der Freigabe gesetzt
insert into public.groups (id, name) values ('00000000-0000-4000-8000-000000000001', 'Unsere Gruppe');

alter table private.group_code add column group_id uuid references public.groups;
update private.group_code set group_id = '00000000-0000-4000-8000-000000000001';

alter table public.participants
  add column group_id uuid not null default '00000000-0000-4000-8000-000000000001' references public.groups,
  add column fig text check (fig in ('fuchs','wolf','baer','adler','stier','steinbock','hai','panther')),
  add column game_since date;
create unique index participants_fig_key on public.participants (group_id, fig);  -- jede Figur nur einmal

create table private.devices (user_id uuid primary key references auth.users on delete cascade,
  participant_id uuid not null references public.participants on delete cascade, created_at timestamptz not null default now());
create index on private.devices (participant_id);
create table private.return_codes (participant_id uuid primary key references public.participants on delete cascade, hash text not null);
create table private.attempts (user_id uuid not null, at timestamptz not null default now());
create index on private.attempts (user_id, at);

-- 4. SPIELDATEN: das Ereignisprotokoll ------------------------
create table public.rounds (
  id uuid primary key default gen_random_uuid(), group_id uuid not null references public.groups on delete cascade,
  no int not null, start_date date not null, end_date date not null, config jsonb not null,
  stake text check (length(stake) <= 120), stake_by uuid references public.participants on delete set null,
  finalized_at timestamptz, results jsonb, unique (group_id, no));
create table public.workouts (
  id uuid primary key, round_id uuid not null references public.rounds on delete cascade,
  participant_id uuid not null references public.participants on delete cascade, day date not null,
  sport text check (length(sport) <= 40), note text check (length(note) <= 200), photo text,
  created_at timestamptz not null, unique (participant_id, day));  -- eine Einheit pro Tag
create index on public.workouts (round_id);
create table public.goals (
  participant_id uuid not null references public.participants on delete cascade, week_start date not null,
  goal int not null check (goal between 2 and 5), primary key (participant_id, week_start));
create table public.jokers (
  participant_id uuid not null references public.participants on delete cascade, week_start date not null,
  round_id uuid not null references public.rounds on delete cascade, primary key (participant_id, week_start));
create index on public.jokers (round_id);
create table public.triggers (  -- erreichte Aufgaben- und Geschenkfelder
  id uuid primary key default gen_random_uuid(), round_id uuid not null references public.rounds on delete cascade,
  participant_id uuid not null references public.participants on delete cascade,
  field int not null, kind text not null check (kind in ('task', 'gift')), created_at timestamptz not null,
  task_no int references public.tasks, due_at timestamptz, status text not null default 'open' check (status in ('open', 'done', 'declined')),
  gift_to uuid references public.participants on delete cascade, message text check (length(message) <= 80), done_at timestamptz,
  unique (round_id, participant_id, field));
create index on public.triggers (gift_to);
create index on public.triggers (participant_id);
create table public.finishes (
  round_id uuid not null references public.rounds on delete cascade, participant_id uuid not null references public.participants on delete cascade,
  at timestamptz not null, primary key (round_id, participant_id));
create index on public.finishes (participant_id);
create table public.news (
  id bigint generated always as identity primary key, group_id uuid not null references public.groups on delete cascade,
  participant_id uuid references public.participants on delete cascade, kind text not null, data jsonb not null default '{}',
  workout_id uuid references public.workouts on delete cascade, created_at timestamptz not null);
create index on public.news (group_id, id desc);
create index on public.news (participant_id);
create index on public.news (workout_id);
create table public.reactions (
  news_id bigint not null references public.news on delete cascade, participant_id uuid not null references public.participants on delete cascade,
  emoji text not null check (emoji in ('💪','🔥','👏','😂','😱','❤️')), primary key (news_id, participant_id, emoji));
create index on public.reactions (participant_id);
create table public.group_pulse (group_id uuid primary key references public.groups on delete cascade, v bigint not null default 0);
insert into public.group_pulse (group_id) values ('00000000-0000-4000-8000-000000000001');

-- 5. RECHENREGELN ---------------------------------------------
create function private.jetzt() returns timestamptz language sql stable set search_path = '' as 'select now()';
create function private.heute() returns date language sql stable set search_path = '' as
  $$select (private.jetzt() at time zone 'Europe/Berlin')::date$$;
create function private.montag(d date) returns date language sql immutable set search_path = '' as
  $$select d - (extract(isodow from d)::int - 1)$$;

create function private.my_id() returns uuid language sql stable security definer set search_path = '' as
  $$select d.participant_id from private.devices d where d.user_id = (select auth.uid())$$;
create function private.my_group() returns uuid language sql stable security definer set search_path = '' as
  $$select p.group_id from public.participants p where p.id = private.my_id()$$;

-- Schweinehund: folgt allein aus dem Datum, läuft also auch ohne geöffnete App.
create function private.dog_pos(r public.rounds, d date) returns int language sql stable set search_path = '' as $$
  select case when d < r.start_date then 0 else
    x.w * jsonb_array_length(r.config->'dog_days') +
    (select count(*)::int from jsonb_array_elements_text(r.config->'dog_days') t where t::int <= x.r) end
  from (select least(d - r.start_date, (r.config->>'weeks')::int * 7) / 7 as w, least(d - r.start_date, (r.config->>'weeks')::int * 7) % 7 as r) x$$;

-- Schritte über den Weg laufen: Brücken und erledigte Aufgaben wirken unterwegs.
create function private.advance(steps int, cfg jsonb, done int[], out pos int, out crossed int[])
language plpgsql immutable set search_path = '' as $$
declare jump int := 0; k text;
begin
  pos := 0; crossed := '{}';
  while (steps > 0 or jump > 0) and pos < (cfg->>'fields')::int loop
    if jump > 0 then jump := jump - 1; else steps := steps - 1; end if;
    pos := pos + 1; k := cfg->'special'->>pos::text;
    if k is not null then
      crossed := crossed || pos;
      if k = 'bridge' then jump := jump + (cfg->>'bridge_steps')::int;
      elsif k = 'task' and pos = any(done) then steps := steps + 1; end if;
    end if;
  end loop;
end $$;

-- Der komplette Spielstand einer Person, jedes Mal frisch aus dem Protokoll.
create function private.calc(pid uuid, rid uuid) returns jsonb language plpgsql stable set search_path = '' as $$
declare
  r public.rounds; c jsonb; since date; t date := private.heute(); w date; n int; g int; j bool; ok bool;
  base int := 0; run int := 0; goals int := 0; streaks int := 0; joks int := 0; credit int; a record; wk jsonb := '[]'; dog int;
begin
  select * into r from public.rounds where id = rid;
  if r.id is null then return null; end if;
  c := r.config;
  select game_since into since from public.participants where id = pid;
  for i in 0 .. (c->>'weeks')::int - 1 loop
    w := r.start_date + 7 * i;
    exit when w > t;
    continue when w + 6 < since;
    select least(count(*), (c->>'max_per_week')::int) into n from public.workouts x where x.participant_id = pid and x.day between w and w + 6;
    g := coalesce((select x.goal from public.goals x where x.participant_id = pid and x.week_start <= w order by x.week_start desc limit 1), 3);
    j := exists (select 1 from public.jokers x where x.participant_id = pid and x.week_start = w);
    ok := n >= g and not j; base := base + n;
    if j then joks := joks + 1; end if;
    if ok then
      base := base + (c->>'goal_bonus')::int; goals := goals + 1; run := run + 1;
      if run = (c->>'streak_len')::int then base := base + (c->>'streak_bonus')::int; streaks := streaks + 1; run := 0; end if;
    elsif not j and t > w + 7 then run := 0;  -- erst dienstags, sonntags darf man montags nachtragen
    end if;
    wk := wk || jsonb_build_object('start', w, 'n', n, 'goal', g, 'joker', j, 'ok', ok);
  end loop;
  base := base + (select count(*) from public.triggers x where x.round_id = rid and x.kind = 'gift' and x.gift_to = pid);
  select * into a from private.advance(base, c, array(select x.field from public.triggers x
    where x.round_id = rid and x.participant_id = pid and x.kind = 'task' and x.status = 'done'));
  credit := jsonb_array_length(c->'dog_days') * (joks + greatest(0, (since - r.start_date) / 7));
  dog := private.dog_pos(r, t);
  return jsonb_build_object('pos', a.pos, 'crossed', to_jsonb(a.crossed), 'weeks', wk, 'run', run, 'goals', goals, 'streaks', streaks,
    'jokers', joks, 'credit', credit, 'dist', a.pos + credit - dog);
end $$;

create function private.say(gid uuid, pid uuid, k text, d jsonb default '{}', wid uuid default null) returns void
language sql set search_path = '' as
  $$insert into public.news (group_id, participant_id, kind, data, workout_id, created_at) values (gid, pid, k, d, wid, private.jetzt())$$;
create function private.fail(msg text) returns void language plpgsql set search_path = '' as
  $$begin raise exception '%', msg using errcode = 'P0001'; end$$;

-- Runden anlegen und abschließen. Sperrt die Gruppe, damit nichts gleichzeitig doppelt zählt.
create function private.ensure(gid uuid) returns uuid language plpgsql set search_path = '' as $$
declare g public.groups; r public.rounds; t date := private.heute(); cfg jsonb; res jsonb; win bool;
begin
  select * into g from public.groups where id = gid for update;
  if g.first_start is null then return null; end if;
  loop
    select * into r from public.rounds where group_id = gid order by no desc limit 1;
    exit when r.id is not null and r.end_date >= t;
    select config into cfg from public.game_settings;
    insert into public.rounds (group_id, no, start_date, end_date, config)
    select gid, coalesce(r.no, 0) + 1, s, s + (cfg->>'weeks')::int * 7 - 1, cfg from (select coalesce(r.end_date + 1, g.first_start) as s) x;
  end loop;
  for r in select * from public.rounds where group_id = gid and finalized_at is null and end_date + 1 < t order by no loop
    select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'fig', p.fig, 'pos', (x.c->>'pos')::int, 'dist', (x.c->>'dist')::int, 'at', f.at)
             order by f.at nulls last, (x.c->>'pos')::int desc, p.name), bool_and((x.c->>'dist')::int >= 0)
      into res, win
      from public.participants p cross join lateral (select private.calc(p.id, r.id) as c) x
      left join public.finishes f on f.round_id = r.id and f.participant_id = p.id
      where p.group_id = gid and p.fig is not null and p.game_since <= r.end_date;
    update public.rounds set finalized_at = private.jetzt(), results = jsonb_build_object('players', coalesce(res, '[]'), 'win', coalesce(win, false)) where id = r.id;
    if res is not null then perform private.say(gid, null, 'round_end', jsonb_build_object('no', r.no, 'win', win)); end if;
  end loop;
  select * into r from public.rounds where group_id = gid order by no desc limit 1;
  return r.id;
end $$;

-- Nach jeder Änderung: erreichte Felder, Zieleinlauf und Neuigkeiten nachführen.
create function private.sync(pid uuid, rid uuid, bef jsonb, wid uuid default null) returns void language plpgsql set search_path = '' as $$
declare r public.rounds; aft jsonb := private.calc(pid, rid); f int; k text; fresh bool;
begin
  select * into r from public.rounds where id = rid;
  for f in select x::int from jsonb_array_elements_text(aft->'crossed') x loop
    k := r.config->'special'->>f::text;
    if k in ('task', 'gift') then
      insert into public.triggers (round_id, participant_id, field, kind, created_at, task_no, due_at)
      values (rid, pid, f, k, private.jetzt(),
        case when k = 'task' then ((hashtext(rid::text || pid::text)::bigint & 1023) + f * 7) % 25 end,
        case when k = 'task' then private.jetzt() + make_interval(hours => (r.config->>'task_hours')::int) end)
      on conflict do nothing;
    end if;
  end loop;
  if (aft->>'goals')::int > (bef->>'goals')::int then perform private.say(r.group_id, pid, 'goal', '{}', wid); end if;
  if (aft->>'streaks')::int > (bef->>'streaks')::int then perform private.say(r.group_id, pid, 'streak', '{}', wid); end if;
  if (bef->>'dist')::int < 0 and (aft->>'dist')::int >= 0 then perform private.say(r.group_id, pid, 'shaken', '{}', wid); end if;
  if (aft->>'pos')::int >= (r.config->>'fields')::int then
    fresh := not exists (select 1 from public.finishes where round_id = rid);
    insert into public.finishes values (rid, pid, private.jetzt()) on conflict do nothing;
    if found then perform private.say(r.group_id, pid, 'finish', jsonb_build_object('first', fresh), wid); end if;
  else
    delete from public.finishes where round_id = rid and participant_id = pid;
  end if;
end $$;
create function private.bump(gid uuid) returns void language sql set search_path = '' as
  $$update public.group_pulse set v = v + 1 where group_id = gid$$;

-- 6. FUNKTIONEN FÜR DIE APP -----------------------------------
create function public.get_state() returns jsonb language plpgsql security definer set search_path = '' as $$
declare me public.participants; r public.rounds; rid uuid; t date := private.heute(); out jsonb; c jsonb;
begin
  select * into me from public.participants where id = private.my_id();
  if me.id is null then return null; end if;
  rid := private.ensure(me.group_id);
  select * into r from public.rounds where id = rid;
  if r.id is not null then c := private.calc(me.id, r.id); end if;
  select jsonb_build_object(
    'v', (select v from public.group_pulse where group_id = me.group_id), 'today', t, 'now', private.jetzt(),
    'config', coalesce(r.config, (select config from public.game_settings)),
    'me', jsonb_build_object('id', me.id, 'name', me.name, 'fig', me.fig, 'since', me.game_since, 'group', me.group_id,
      'has_code', exists (select 1 from private.return_codes where participant_id = me.id),
      'invite', (select code from private.group_code where group_id = me.group_id)),
    'round', case when r.id is not null then jsonb_build_object('id', r.id, 'no', r.no, 'start', r.start_date, 'end', r.end_date,
      'week', case when t >= r.start_date then (t - r.start_date) / 7 + 1 else 0 end, 'stake', r.stake, 'can_stake', t < r.start_date + 7) end,
    'dog', case when r.id is not null then private.dog_pos(r, t) else 0 end,
    'names', (select jsonb_object_agg(id, name) from public.participants where group_id = me.group_id),
    'figs', (select coalesce(jsonb_object_agg(fig, name), '{}') from public.participants where group_id = me.group_id and fig is not null),
    'players', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'fig', p.fig, 'pos', coalesce(x.c->'pos', '0'),
        'dist', coalesce(x.c->'dist', '0'), 'week', case when jsonb_array_length(x.c->'weeks') > 0 then x.c->'weeks'->-1 end, 'at', f.at) order by p.created_at), '[]')
      from public.participants p left join lateral (select private.calc(p.id, r.id) as c where r.id is not null) x on true
      left join public.finishes f on f.round_id = r.id and f.participant_id = p.id
      where p.group_id = me.group_id and p.fig is not null),
    'mine', c || jsonb_build_object('next_goal', (select goal from public.goals where participant_id = me.id and week_start > t order by week_start limit 1)),
    'goal', coalesce((select goal from public.goals where participant_id = me.id and week_start <= t order by week_start desc limit 1), 3),
    'open', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'field', x.field, 'due', x.due_at, 'text', k.text, 'easier', k.easier) order by x.created_at, x.field), '[]')
      from public.triggers x join public.rounds y on y.id = x.round_id left join public.tasks k on k.no = x.task_no
      where x.participant_id = me.id and x.status = 'open' and y.finalized_at is null and (x.due_at is null or x.due_at > private.jetzt())
        and private.calc(me.id, y.id)->'crossed' @> to_jsonb(x.field)),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'day', x.day, 'sport', x.sport, 'note', x.note, 'photo', x.photo, 'at', x.created_at,
        'del', y.finalized_at is null and x.created_at > private.jetzt() - make_interval(hours => (y.config->>'delete_hours')::int)) order by x.day desc), '[]')
      from public.workouts x join public.rounds y on y.id = x.round_id where x.participant_id = me.id),
    'news', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'who', n.participant_id, 'kind', n.kind, 'data', n.data, 'at', n.created_at,
        'w', case when n.kind = 'workout' then (select jsonb_build_object('day', w.day, 'sport', w.sport, 'note', w.note, 'photo', w.photo) from public.workouts w where w.id = n.workout_id) end,
        're', (select coalesce(jsonb_object_agg(e.emoji, e.ids), '{}') from (select emoji, jsonb_agg(participant_id) as ids from public.reactions where news_id = n.id group by emoji) e)) order by n.id desc), '[]')
      from (select * from public.news where group_id = me.group_id order by id desc limit 40) n),
    'past', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'no', no, 'start', start_date, 'end', end_date, 'stake', stake, 'results', results) order by no desc), '[]')
      from public.rounds where group_id = me.group_id and finalized_at is not null),
    'old', (select coalesce(jsonb_agg(jsonb_build_object('date', s.date, 'kind', s.kind, 'minutes', s.minutes, 'note', s.note,
        'ex', (select jsonb_agg(jsonb_build_object('name', q.name, 'sets', e->'sets')) from jsonb_array_elements(s.entries) e left join public.exercises q on q.id::text = e->>'exercise_id')) order by s.date desc), '[]')
      from public.sessions s where s.participant_id = me.id)
  ) into out;
  return out;
end $$;

-- Gemeinsamer Anfang aller Aktionen: wer bin ich, Gruppe sperren.
create function private.player() returns public.participants language plpgsql set search_path = '' as $$
declare p public.participants;
begin
  select * into p from public.participants where id = private.my_id();
  if p.id is null then perform private.fail('Dieses Gerät ist noch keinem Mitspieler zugeordnet.'); end if;
  perform private.ensure(p.group_id);
  return p;
end $$;
create function private.check_code(p_code text) returns uuid language plpgsql set search_path = '' as $$
declare u uuid := auth.uid(); g uuid;
begin
  if u is null then perform private.fail('Die Anmeldung hat nicht geklappt. Lade die Seite neu.'); end if;
  if (select count(*) from private.attempts where user_id = u and at > now() - interval '1 hour') >= 30 then return null; end if;
  insert into private.attempts values (u);
  select group_id into g from private.group_code where code = lower(normalize(regexp_replace(trim(p_code), '[\s-]+', ' ', 'g'), nfc));
  return g;
end $$;

-- Falscher Code gibt null zurück (kein Fehler), damit der Versuch gezählt bleibt.
create function public.peek_group(p_code text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare g uuid := private.check_code(p_code);
begin
  if g is null then return null; end if;
  return jsonb_build_object('figs', (select coalesce(jsonb_object_agg(fig, name), '{}') from public.participants where group_id = g and fig is not null),
    'free', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name) order by name), '[]') from public.participants p
      where group_id = g and not exists (select 1 from private.devices d where d.participant_id = p.id)));
end $$;

create function public.claim_player(p_code text, p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare g uuid := private.check_code(p_code);
begin
  if g is null then return null; end if;
  if private.my_id() is not null then return public.get_state(); end if;
  perform 1 from public.groups where id = g for update;
  if not exists (select 1 from public.participants where id = p_id and group_id = g) then perform private.fail('Diesen Mitspieler gibt es nicht mehr.'); end if;
  if exists (select 1 from private.devices where participant_id = p_id) then perform private.fail('Dieser Name ist schon mit einem Handy verbunden. Nutz deinen Rückkehr-Code.'); end if;
  insert into private.devices (user_id, participant_id) values (auth.uid(), p_id);
  return public.get_state();
end $$;

create function private.set_fig(p public.participants, p_fig text, p_goal int) returns void language plpgsql set search_path = '' as $$
begin
  begin
    update public.participants set fig = p_fig, game_since = coalesce(game_since, private.heute()) where id = p.id;
  exception when unique_violation then perform private.fail('Diese Figur hat sich gerade jemand anderes geschnappt. Wähl eine andere.');
  end;
  if p.fig is null then
    insert into public.goals values (p.id, private.montag(private.heute()), coalesce(p_goal, 3)) on conflict do nothing;
    perform private.say(p.group_id, p.id, 'joined');
  end if;
  perform private.bump(p.group_id);
end $$;

create function public.join_group(p_code text, p_name text, p_fig text, p_goal int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare g uuid := private.check_code(p_code); p public.participants;
begin
  if g is null then return null; end if;
  if private.my_id() is not null then return public.get_state(); end if;
  if p_fig is null then perform private.fail('Wähl zuerst eine Figur.'); end if;
  perform private.ensure(g);
  begin
    insert into public.participants (name, group_id) values (trim(p_name), g) returning * into p;
  exception when unique_violation then perform private.fail('Diesen Namen gibt es schon.');
    when check_violation then perform private.fail('Der Name braucht 1 bis 30 Zeichen.');
  end;
  insert into private.devices (user_id, participant_id) values (auth.uid(), p.id);
  perform private.set_fig(p, p_fig, p_goal);
  return public.get_state();
end $$;

create function public.choose_fig(p_fig text, p_goal int default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player();
begin
  if p_fig is null then perform private.fail('Wähl zuerst eine Figur.'); end if;
  perform private.set_fig(p, p_fig, p_goal); return public.get_state();
end $$;

create function public.new_return_code() returns text language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); c text;
begin
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + get_byte(b, i) % 31, 1), '') into c
    from (select extensions.gen_random_bytes(12) as b) x, generate_series(0, 11) i;
  insert into private.return_codes values (p.id, encode(extensions.digest(c, 'sha256'), 'hex')) on conflict (participant_id) do update set hash = excluded.hash;
  return substr(c, 1, 4) || '-' || substr(c, 5, 4) || '-' || substr(c, 9, 4);
end $$;
create function public.redeem_return_code(p_code text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); pid uuid;
begin
  if u is null or (select count(*) from private.attempts where user_id = u and at > now() - interval '1 hour') >= 30 then return null; end if;
  insert into private.attempts values (u);
  select participant_id into pid from private.return_codes
    where hash = encode(extensions.digest(upper(regexp_replace(p_code, '[^A-Za-z0-9]', '', 'g')), 'sha256'), 'hex');
  if pid is null then return null; end if;
  insert into private.devices (user_id, participant_id) values (u, pid) on conflict (user_id) do update set participant_id = excluded.participant_id;
  return public.get_state();
end $$;

create function public.log_workout(p_id uuid, p_day date, p_sport text default null, p_note text default null, p_photo text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); r public.rounds; t date := private.heute(); bef jsonb;
begin
  if exists (select 1 from public.workouts where id = p_id and participant_id = p.id) then return public.get_state(); end if;  -- zweiter Versuch nach Funkloch
  if p.fig is null then perform private.fail('Wähl zuerst eine Figur.'); end if;
  if p_day is null or p_day not in (t, t - 1) then perform private.fail('Eintragen geht nur für heute und gestern.'); end if;
  if p_day < p.game_since then perform private.fail('Dieser Tag liegt vor deinem Einstieg.'); end if;
  select * into r from public.rounds where group_id = p.group_id and p_day between start_date and end_date and finalized_at is null;
  if r.id is null then perform private.fail('An diesem Tag lief noch keine Runde.'); end if;
  if exists (select 1 from public.workouts where participant_id = p.id and day = p_day) then
    perform private.fail(case when p_day = t then 'Für heute' else 'Für gestern' end || ' ist schon eine Einheit eingetragen. Pro Tag zählt eine.'); end if;
  if p_photo is not null and p_photo not like p.group_id || '/' || p.id || '/%' then perform private.fail('Das Foto gehört nicht zu dir.'); end if;
  bef := private.calc(p.id, r.id);
  insert into public.workouts values (p_id, r.id, p.id, p_day, nullif(trim(p_sport), ''), nullif(trim(p_note), ''), p_photo, private.jetzt());
  perform private.say(p.group_id, p.id, 'workout', '{}', p_id);
  perform private.sync(p.id, r.id, bef, p_id);
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

create function public.delete_workout(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); w public.workouts; r public.rounds; alt jsonb; bef jsonb; k text;
begin
  select * into w from public.workouts where id = p_id and participant_id = p.id;
  if w.id is null then return public.get_state(); end if;
  select * into r from public.rounds where id = w.round_id;
  if r.finalized_at is not null or w.created_at <= private.jetzt() - make_interval(hours => (r.config->>'delete_hours')::int) then
    perform private.fail('Einträge lassen sich nur 24 Stunden lang löschen.'); end if;
  alt := private.calc(p.id, r.id);
  delete from public.workouts where id = p_id;
  bef := private.calc(p.id, r.id);
  -- Meldungen zurücknehmen, die ohne diesen Eintrag nicht mehr stimmen
  foreach k in array array['goal', 'streak', 'finish', 'shaken'] loop
    if (case k when 'goal' then (bef->>'goals')::int < (alt->>'goals')::int when 'streak' then (bef->>'streaks')::int < (alt->>'streaks')::int
        when 'finish' then (bef->>'pos')::int < (r.config->>'fields')::int else (bef->>'dist')::int < 0 end) then
      delete from public.news where id = (select max(id) from public.news where participant_id = p.id and kind = k and created_at >= w.created_at);
    end if;
  end loop;
  perform private.sync(p.id, r.id, bef);
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

create function public.set_goal(p_goal int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player();
begin
  if p_goal is null or p_goal not between 2 and 5 then perform private.fail('Das Wochenziel liegt zwischen 2 und 5.'); end if;
  insert into public.goals values (p.id, private.montag(private.heute()) + 7, p_goal) on conflict (participant_id, week_start) do update set goal = excluded.goal;
  return public.get_state();
end $$;

create function public.use_joker() returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); r public.rounds; t date := private.heute(); w date := private.montag(t); bef jsonb;
begin
  select * into r from public.rounds where group_id = p.group_id and t between start_date and end_date;
  if r.id is null or p.fig is null then perform private.fail('Gerade läuft keine Runde.'); end if;
  if exists (select 1 from public.jokers where participant_id = p.id and week_start = w) then return public.get_state(); end if;
  if (select count(*) from public.jokers where participant_id = p.id and round_id = r.id) >= (r.config->>'jokers')::int then
    perform private.fail('Du hast in dieser Runde keinen Joker mehr.'); end if;
  bef := private.calc(p.id, r.id);
  if (bef->'weeks'->-1->>'ok')::bool then perform private.fail('Dein Wochenziel ist schon geschafft, du brauchst keinen Joker.'); end if;
  insert into public.jokers values (p.id, w, r.id);
  perform private.say(p.group_id, p.id, 'joker');
  perform private.sync(p.id, r.id, bef);
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

create function private.open_trigger(p public.participants, p_id uuid, k text) returns public.triggers language plpgsql set search_path = '' as $$
declare x public.triggers;
begin
  select t.* into x from public.triggers t join public.rounds r on r.id = t.round_id
    where t.id = p_id and t.participant_id = p.id and t.kind = k and t.status = 'open' and r.finalized_at is null and (t.due_at is null or t.due_at > private.jetzt());
  if x.id is null or not private.calc(p.id, x.round_id)->'crossed' @> to_jsonb(x.field) then
    perform private.fail(case when k = 'task' then 'Diese Aufgabe ist nicht mehr offen.' else 'Dieses Geschenk ist nicht mehr offen.' end); end if;
  return x;
end $$;

create function public.answer_task(p_id uuid, p_done bool) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); x public.triggers := private.open_trigger(p, p_id, 'task'); bef jsonb := private.calc(p.id, x.round_id);
begin
  update public.triggers set status = case when p_done then 'done' else 'declined' end, done_at = private.jetzt() where id = x.id;
  if p_done then
    perform private.say(p.group_id, p.id, 'task', jsonb_build_object('text', (select text from public.tasks where no = x.task_no)));
    perform private.sync(p.id, x.round_id, bef);
  end if;
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

create function public.give_gift(p_id uuid, p_to uuid, p_message text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); x public.triggers := private.open_trigger(p, p_id, 'gift'); r public.rounds; bef jsonb;
begin
  if p_to = p.id then perform private.fail('Dich selbst beschenken geht nicht.'); end if;
  select * into r from public.rounds where id = x.round_id;
  if not exists (select 1 from public.participants where id = p_to and group_id = p.group_id and fig is not null and game_since <= r.end_date) then
    perform private.fail('Diese Person spielt noch nicht mit.'); end if;
  bef := private.calc(p_to, r.id);
  if (bef->>'pos')::int >= (r.config->>'fields')::int then perform private.fail('Diese Person ist schon im Ziel.'); end if;
  update public.triggers set status = 'done', gift_to = p_to, message = left(nullif(trim(p_message), ''), 80), done_at = private.jetzt() where id = x.id returning * into x;
  perform private.say(p.group_id, p.id, 'gift', jsonb_build_object('to', p_to, 'msg', x.message));
  perform private.sync(p_to, r.id, bef);
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

create function public.react(p_news bigint, p_emoji text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player();
begin
  if not exists (select 1 from public.news where id = p_news and group_id = p.group_id) then perform private.fail('Diese Neuigkeit gibt es nicht mehr.'); end if;
  delete from public.reactions where news_id = p_news and participant_id = p.id and emoji = p_emoji;
  if not found then insert into public.reactions values (p_news, p.id, p_emoji); end if;
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

create function public.set_stake(p_text text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player(); r public.rounds; s text := left(nullif(trim(p_text), ''), 120);
begin
  select * into r from public.rounds where group_id = p.group_id order by no desc limit 1;
  if r.id is null or private.heute() >= r.start_date + 7 then perform private.fail('Der Einsatz lässt sich nur bis zum Ende der ersten Woche ändern.'); end if;
  if s is distinct from r.stake then
    update public.rounds set stake = s, stake_by = p.id where id = r.id;
    perform private.say(p.group_id, p.id, 'stake', jsonb_build_object('text', s));
    perform private.bump(p.group_id);
  end if;
  return public.get_state();
end $$;

create function public.set_name(p_name text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.participants := private.player();
begin
  begin
    update public.participants set name = trim(p_name) where id = p.id;
  exception when unique_violation then perform private.fail('Diesen Namen gibt es schon.');
    when check_violation then perform private.fail('Der Name braucht 1 bis 30 Zeichen.');
  end;
  perform private.bump(p.group_id);
  return public.get_state();
end $$;

-- 7. ZUGRIFF --------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['game_settings','tasks','groups','rounds','workouts','goals','jokers','triggers','finishes','news','reactions','group_pulse'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
-- Direkt lesbar ist nur der Zähler, der andere Handys über Änderungen informiert.
grant select on public.group_pulse to authenticated;
grant usage on schema private to authenticated;
create policy eigene_gruppe on public.group_pulse for select to authenticated using (group_id = (select private.my_group()));

revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.my_group(), private.my_id() to authenticated;
do $$
declare f text;
begin
  foreach f in array array['get_state()','peek_group(text)','claim_player(text,uuid)','join_group(text,text,text,int)','choose_fig(text,int)','new_return_code()',
    'redeem_return_code(text)','log_workout(uuid,date,text,text,text)','delete_workout(uuid)','set_goal(int)','use_joker()','answer_task(uuid,boolean)',
    'give_gift(uuid,uuid,text)','react(bigint,text)','set_stake(text)','set_name(text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;
alter publication supabase_realtime add table public.group_pulse;

-- 8. FOTOS: privat, nur für die eigene Gruppe -----------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('fotos', 'fotos', false, 600000, '{image/jpeg}');
create policy fotos_lesen on storage.objects for select to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select private.my_group())::text);
create policy fotos_hochladen on storage.objects for insert to authenticated
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select private.my_group())::text and (storage.foldername(name))[2] = (select private.my_id())::text);
create policy fotos_loeschen on storage.objects for delete to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[2] = (select private.my_id())::text);

notify pgrst, 'reload schema';
