-- Höchstens 6 statt 5 Einheiten pro Woche zählen, Mindestdauer 30 statt 20 Minuten.
-- Gilt für alle neuen Runden und für Runden, die noch nicht begonnen haben.
update public.game_settings set config = config || '{"max_per_week": 6, "min_minutes": 30}';
update public.rounds set config = config || '{"max_per_week": 6, "min_minutes": 30}' where start_date > private.heute();
