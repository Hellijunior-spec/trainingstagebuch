-- Regeltests mit verstellbarer Uhr. NUR in einer Testdatenbank ausführen.
create table private.uhr (t timestamptz);
insert into private.uhr values ('2027-01-01 12:00+01');
create or replace function private.jetzt() returns timestamptz language sql stable set search_path = '' as 'select t from private.uhr';
create function pg_temp.am(d text, h text default '12:00') returns void language sql as $$update private.uhr set t = (d || ' ' || h)::timestamp at time zone 'Europe/Berlin'$$;
create function pg_temp.als(n int) returns void language sql as $$select set_config('request.jwt.claims', json_build_object('sub', ('00000000-0000-0000-0000-00000000000' || n)::uuid)::text, false)$$;
create function pg_temp.pos(n text) returns int language sql as $$select (x->>'pos')::int from jsonb_array_elements(public.get_state()->'players') x where x->>'name' = n$$;
create function pg_temp.dist(n text) returns int language sql as $$select (x->>'dist')::int from jsonb_array_elements(public.get_state()->'players') x where x->>'name' = n$$;
create function pg_temp.gleich(was text, ist anyelement, soll anyelement) returns void language plpgsql as $$begin
  if ist is distinct from soll then raise exception 'FEHLER %: ist %, soll %', was, ist, soll; else raise notice 'ok  % = %', was, ist; end if; end$$;
create function pg_temp.fehler(was text, q text, teil text) returns void language plpgsql as $$begin
  begin execute q; exception when others then if sqlerrm like '%' || teil || '%' then raise notice 'ok  % abgelehnt', was; return; end if; raise exception 'FEHLER %: %', was, sqlerrm; end;
  raise exception 'FEHLER %: ging durch', was; end$$;
create function pg_temp.ein(d text) returns void language plpgsql as $$begin perform pg_temp.am(d); perform public.log_workout(gen_random_uuid(), d::date); end$$;
create function pg_temp.news(k text) returns int language sql as $$select count(*)::int from public.news where kind = k$$;
insert into auth.users select ('00000000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 9) n;
\o /dev/null
\set nico '''782553ef-e6d1-4b2c-b3cd-2bf64f3641cc'''
-- Anmeldung
select pg_temp.als(1);
select pg_temp.gleich('falscher Code', public.peek_group('falsch') is null, true);
select pg_temp.gleich('Code aus Link mit Strichen', jsonb_array_length(public.peek_group('Grüne-Kettlebell-42')->'free'), 1);
select public.claim_player('grüne kettlebell 42', :nico);
select pg_temp.gleich('Nico übernommen', public.get_state()->'me'->>'name', 'Nico');
select pg_temp.gleich('alter Eintrag im Verlauf', public.get_state()->'old'->0->>'note', 'Alt');
select public.choose_fig('wolf', 3);
select pg_temp.als(2);
select pg_temp.fehler('Name zweimal übernehmen', $$select public.claim_player('grüne kettlebell 42', '782553ef-e6d1-4b2c-b3cd-2bf64f3641cc')$$, 'schon mit einem Handy');
select pg_temp.fehler('vergebene Figur', $$select public.join_group('grüne kettlebell 42', 'Tim', 'wolf', 2)$$, 'geschnappt');
select public.join_group('grüne kettlebell 42', 'Tim', 'baer', 2);
select pg_temp.fehler('ohne Runde', $$select public.log_workout(gen_random_uuid(), '2027-01-01')$$, 'noch keine Runde');
select pg_temp.als(3); select public.join_group('grüne kettlebell 42', 'Lena', 'hai', 5);
-- Rückkehr-Code
select pg_temp.als(1); select public.new_return_code() as rc \gset
select pg_temp.als(9); select public.redeem_return_code(lower(:'rc'));
select pg_temp.gleich('Rückkehr-Code', public.get_state()->'me'->>'name', 'Nico');
-- Rundenstart
select pg_temp.gleich('Voreinstellung: 6 pro Woche', (config->>'max_per_week')::int, 6) from public.game_settings;
select pg_temp.gleich('Voreinstellung: 30 Minuten', (config->>'min_minutes')::int, 30) from public.game_settings;
select pg_temp.gleich('Hund nach 26 Wochen', private.dog_pos(jsonb_populate_record(null::public.rounds, jsonb_build_object('start_date', '2027-01-04', 'config', config)), '2027-12-01'), 78) from public.game_settings;
select pg_temp.gleich('Weg endet auf 132', (private.advance(500, config, '{}')).pos, 132) from public.game_settings;
select pg_temp.gleich('27 besondere Felder', cardinality((private.advance(132, config, '{}')).crossed), 27) from public.game_settings;
select pg_temp.gleich('neun Aufgaben ohne Wiederholung', count(distinct k::int * 7 % 25)::int, 9) from public.game_settings, jsonb_each_text(config->'special') e(k, v) where v = 'task';
select pg_temp.gleich('Ziel 2 jede Woche bleibt vor dem Hund', (private.advance(26 * 3 + 6 * 2, config, '{}')).pos > 78, true) from public.game_settings;
select public.get_state(); update public.groups set first_start = '2027-01-04'; select public.get_state();
select pg_temp.gleich('Runde endet Sonntag', end_date, '2027-07-04'::date) from public.rounds;
delete from public.rounds; update public.groups set first_start = null;
select pg_temp.gleich('Voreinstellung: 4 Joker', (config->>'jokers')::int, 4) from public.game_settings;
-- Die folgenden Abläufe sind mit 12 Wochen, 60 Feldern, Wochenlimit 5 und 2 Jokern durchgerechnet
update public.game_settings set config = config || '{"max_per_week": 5, "jokers": 2, "weeks": 12, "fields": 60, "special": {"8": "bridge", "20": "bridge", "38": "bridge", "50": "bridge", "4": "task", "16": "task", "30": "task", "42": "task", "12": "gift", "25": "gift", "34": "gift", "55": "gift"}}';
update public.groups set first_start = '2027-01-04';
select pg_temp.gleich('vor dem Start', (public.get_state()->'round'->>'week')::int, 0);
select public.set_stake('zahlt das Essen');
select pg_temp.als(1); select pg_temp.am('2027-01-04');
select public.log_workout('11111111-1111-1111-1111-111111111111', '2027-01-04');
select public.log_workout('11111111-1111-1111-1111-111111111111', '2027-01-04');
select pg_temp.gleich('doppelt gesendet zählt einmal', pg_temp.pos('Nico'), 1);
select pg_temp.fehler('zweite Einheit am Tag', $$select public.log_workout(gen_random_uuid(), '2027-01-04')$$, 'schon eine Einheit');
select pg_temp.fehler('Datum vorgestern', $$select public.log_workout(gen_random_uuid(), '2027-01-02')$$, 'heute und gestern');
select pg_temp.fehler('Zukunft', $$select public.log_workout(gen_random_uuid(), '2027-01-05')$$, 'heute und gestern');
select pg_temp.am('2027-01-05', '23:59'); select pg_temp.gleich('Hund Dienstag 23:59', (public.get_state()->>'dog')::int, 0);
select pg_temp.am('2027-01-06', '00:00'); select pg_temp.gleich('Hund Mittwoch 0:00', (public.get_state()->>'dog')::int, 1);
select pg_temp.gleich('Gleichstand ist sicher', pg_temp.dist('Nico'), 0);
select pg_temp.gleich('Tim eingeholt', pg_temp.dist('Tim'), -1);
select pg_temp.als(2); select pg_temp.ein('2027-01-06');
select pg_temp.gleich('Tim gleichauf = abgeschüttelt', pg_temp.news('shaken'), 1);
-- Aufgabe auf Feld 4: Nico 3 Einheiten + Bonus = Feld 4
select pg_temp.als(1); select pg_temp.ein('2027-01-06'); select pg_temp.ein('2027-01-07');
select pg_temp.gleich('Ziel 3 erreicht: 3+1', pg_temp.pos('Nico'), 4);
select public.get_state()->'open'->0->>'id' as t \gset
select public.answer_task(:'t', true);
select pg_temp.gleich('Aufgabe geschafft', pg_temp.pos('Nico'), 5);
select pg_temp.fehler('Aufgabe zweimal', format('select public.answer_task(%L, true)', :'t'), 'nicht mehr offen');
select id as w from public.workouts where day = '2027-01-07' \gset
select pg_temp.als(2); select public.delete_workout(:'w');
select pg_temp.als(1); select pg_temp.gleich('fremder Eintrag bleibt', pg_temp.pos('Nico'), 5);
select public.delete_workout(:'w');
select pg_temp.gleich('Löschen nimmt Einheit, Bonus und Aufgabe zurück', pg_temp.pos('Nico'), 2);
select pg_temp.ein('2027-01-07'); select pg_temp.gleich('wieder eingetragen', pg_temp.pos('Nico'), 5);
select pg_temp.am('2027-01-08', '12:01'); select id as w from public.workouts where day = '2027-01-07' \gset
select pg_temp.fehler('Löschen nach 24 Stunden', format('select public.delete_workout(%L)', :'w'), '24 Stunden');
-- Mehrere Sonderfelder: 5 -> 8 Brücke -> 10
select pg_temp.ein('2027-01-08'); select pg_temp.ein('2027-01-09'); select pg_temp.gleich('7 Schritte', pg_temp.pos('Nico'), 7);
select pg_temp.am('2027-01-10'); select public.log_workout(gen_random_uuid(), '2027-01-10');
-- Löschen eines früheren Eintrags nimmt auch die Meldung zurück
select pg_temp.als(3); select public.set_goal(2); select pg_temp.gleich('Lena ohne Zielmeldung', (select count(*)::int from public.news n join public.participants p on p.id = n.participant_id where p.name = 'Lena' and n.kind = 'goal'), 0);
select pg_temp.als(1);
select pg_temp.gleich('sechste Einheit zählt nicht', pg_temp.pos('Nico'), 7);
-- Wochenwechsel: Sonntag am Montag nachtragen, Tim hat Ziel 2
select pg_temp.als(2); select pg_temp.am('2027-01-11'); select public.log_workout(gen_random_uuid(), '2027-01-10');
select pg_temp.gleich('Nachtrag löst Wochenbonus der Vorwoche aus', pg_temp.pos('Tim'), 3);
select public.set_goal(4); select pg_temp.gleich('neues Ziel noch nicht aktiv', (public.get_state()->>'goal')::int, 2);
select pg_temp.gleich('neues Ziel vorgemerkt', (public.get_state()->'mine'->>'next_goal')::int, 4);
-- Nico: 7 -> 8 löst Brücke aus -> 10; dann 11, 12 (Geschenk) + Bonus 13
select pg_temp.als(1); select pg_temp.ein('2027-01-11'); select pg_temp.gleich('Brücke 8 -> 10', pg_temp.pos('Nico'), 10);
select pg_temp.ein('2027-01-12'); select pg_temp.ein('2027-01-13');
select pg_temp.gleich('zwei Wochen, Feld 13', pg_temp.pos('Nico'), 13);
select x->>'id' as g from jsonb_array_elements(public.get_state()->'open') x where x->>'kind' = 'gift' \gset
select id as tim from public.participants where name = 'Tim' \gset
select id as lena from public.participants where name = 'Lena' \gset
select pg_temp.fehler('sich selbst beschenken', format('select public.give_gift(%L, %L)', :'g', '782553ef-e6d1-4b2c-b3cd-2bf64f3641cc'), 'selbst');
select public.give_gift(:'g', :'tim', 'Los!');
select pg_temp.gleich('Tim beschenkt', pg_temp.pos('Tim'), 4);
select pg_temp.fehler('Geschenk zweimal', format('select public.give_gift(%L, %L)', :'g', :'lena'), 'nicht mehr offen');
select pg_temp.als(3); select pg_temp.am('2027-01-13'); select public.log_workout('33333333-3333-3333-3333-333333333333', '2027-01-12'); select public.log_workout(gen_random_uuid(), '2027-01-13');
select pg_temp.gleich('Lenas Ziel gemeldet', (select count(*)::int from public.news n join public.participants p on p.id = n.participant_id where p.name = 'Lena' and n.kind = 'goal'), 1);
select public.delete_workout('33333333-3333-3333-3333-333333333333');
select pg_temp.gleich('Meldung zurückgenommen', (select count(*)::int from public.news n join public.participants p on p.id = n.participant_id where p.name = 'Lena' and n.kind = 'goal'), 0);
select pg_temp.als(1);
-- Joker: Woche 3, Serie bleibt; Gutschrift 3
select pg_temp.am('2027-01-18'); select pg_temp.dist('Nico') as d \gset
select public.use_joker(); select pg_temp.gleich('Joker schreibt 3 gut', pg_temp.dist('Nico'), :d + 3);
select pg_temp.gleich('Position unverändert', pg_temp.pos('Nico'), 13);
select pg_temp.gleich('Serie steht bei 2', (public.get_state()->'mine'->>'run')::int, 2);
select pg_temp.ein('2027-01-25'); select pg_temp.gleich('Serie übersteht Joker', (public.get_state()->'mine'->>'run')::int, 2);
select pg_temp.ein('2027-01-26'); select pg_temp.ein('2027-01-27');
select pg_temp.gleich('Woche 4: 13+3+1', pg_temp.pos('Nico'), 17); select pg_temp.gleich('Serie 3', (public.get_state()->'mine'->>'run')::int, 3);
-- Serie voll: 17 +3 = 20 (Brücke -> 22) +1 +2 = 25 (Geschenk)
select pg_temp.ein('2027-02-01'); select pg_temp.ein('2027-02-02'); select pg_temp.gleich('19', pg_temp.pos('Nico'), 19);
select pg_temp.ein('2027-02-03'); select pg_temp.gleich('Einheit+Brücke+Bonus+Serie', pg_temp.pos('Nico'), 25);
select pg_temp.gleich('neue Viererserie', (public.get_state()->'mine'->>'run')::int, 0); select pg_temp.gleich('Serien-Neuigkeit', pg_temp.news('streak'), 1);
-- Aufgabe verfällt nach 48 Stunden
select pg_temp.gleich('nur Geschenk offen, Aufgabe 16 verfallen', (select string_agg(x->>'kind', ',') from jsonb_array_elements(public.get_state()->'open') x), 'gift');
-- später Einstieg: Mi in Woche 5 -> 4 volle Wochen = 12 Felder
select pg_temp.als(4); select public.join_group('grüne kettlebell 42', 'Ben', 'adler', 2);
select pg_temp.gleich('Hund steht auf 13', (public.get_state()->>'dog')::int, 13);
select pg_temp.gleich('später Einstieg: 0+12-13', pg_temp.dist('Ben'), -1); select pg_temp.gleich('Ben auf Start', pg_temp.pos('Ben'), 0);
-- Joker-Grenze
select pg_temp.als(1); select pg_temp.am('2027-02-08'); select public.use_joker(); select pg_temp.am('2027-02-15');
select pg_temp.fehler('dritter Joker', 'select public.use_joker()', 'keinen Joker');
-- verpasste Woche bricht erst Dienstag
select pg_temp.als(1); select pg_temp.ein('2027-02-15'); select pg_temp.ein('2027-02-16'); select pg_temp.ein('2027-02-17');
select pg_temp.gleich('run 1', (public.get_state()->'mine'->>'run')::int, 1);
select pg_temp.am('2027-03-01'); select pg_temp.gleich('Montag noch 1', (public.get_state()->'mine'->>'run')::int, 1);
select pg_temp.am('2027-03-02', '00:01'); select pg_temp.gleich('Dienstag gerissen', (public.get_state()->'mine'->>'run')::int, 0);
-- Zieleinlauf
do $$ declare d date := '2027-03-02'; begin while d <= '2027-03-25' loop perform pg_temp.ein(d::text); d := d + 1; end loop; end $$;
select pg_temp.gleich('Einsatz gesperrt', (public.get_state()->'round'->>'can_stake')::bool, false);
insert into public.triggers (round_id, participant_id, field, kind, created_at, status, gift_to) select id, :'lena', 900 + n, 'gift', now(), 'done', :nico from public.rounds, generate_series(1, 40) n where no = 1;
select id as w from public.workouts where participant_id = :nico and day = '2027-03-25' \gset
select public.delete_workout(:'w'); select pg_temp.ein('2027-03-25');
select pg_temp.gleich('Ziel gekappt', pg_temp.pos('Nico'), 60); select pg_temp.gleich('ein Zieleinlauf', pg_temp.news('finish'), 1);
-- Rundenende
select pg_temp.am('2027-03-29'); select pg_temp.gleich('neue Runde Montag', (public.get_state()->'round'->>'no')::int, 2);
select pg_temp.gleich('alte noch offen', jsonb_array_length(public.get_state()->'past'), 0); select pg_temp.gleich('alle auf Start', pg_temp.pos('Nico'), 0);
select public.log_workout(gen_random_uuid(), '2027-03-28'); select pg_temp.gleich('Sonntag zählt zur alten Runde', pg_temp.pos('Nico'), 0);
select pg_temp.am('2027-03-30', '00:01'); select pg_temp.gleich('Dienstag abgerechnet', public.get_state()->'past'->0->'results'->'players'->0->>'name', 'Nico');
select pg_temp.gleich('nicht alle vor dem Hund', (public.get_state()->'past'->0->'results'->>'win')::bool, false);
select pg_temp.gleich('Hund Ende', private.dog_pos(r, '2027-05-01'), 36) from public.rounds r where no = 1;
select pg_temp.gleich('Sommerzeit Datum', private.heute(), '2027-03-30'::date);
select public.react((select max(id) from public.news), '🔥'); select pg_temp.gleich('Reaktion', (select count(*)::int from public.reactions), 1);
-- Vier Joker: der vierte geht, der fünfte nicht
update public.rounds set config = config || '{"jokers": 4}' where no = 2; select pg_temp.als(4);
select pg_temp.am('2027-04-05'); select public.use_joker(); select pg_temp.am('2027-04-12'); select public.use_joker();
select pg_temp.am('2027-04-19'); select public.use_joker(); select pg_temp.am('2027-04-26'); select public.use_joker();
select pg_temp.gleich('vier Joker eingesetzt', (public.get_state()->'mine'->>'jokers')::int, 4);
select pg_temp.am('2027-05-03'); select pg_temp.fehler('fünfter Joker', 'select public.use_joker()', 'keinen Joker');
-- Wochenlimit 6: sieben Tage Sport, sechs zählen
update public.rounds set config = config || '{"max_per_week": 6}' where no = 2;
select pg_temp.als(3); do $$ declare d date := '2027-04-05'; begin while d <= '2027-04-10' loop perform pg_temp.ein(d::text); d := d + 1; end loop; end $$;
select pg_temp.gleich('sechste Einheit zählt', (public.get_state()->'mine'->'weeks'->-1->>'n')::int, 6);
select pg_temp.pos('Lena') as vor \gset
select pg_temp.ein('2027-04-11'); select pg_temp.gleich('siebte zählt nicht', (public.get_state()->'mine'->'weeks'->-1->>'n')::int, 6); select pg_temp.gleich('siebte bewegt nicht', pg_temp.pos('Lena'), :vor);
\o
\echo ALLE REGELTESTS BESTANDEN
