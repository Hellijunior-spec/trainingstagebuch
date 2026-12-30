-- Eine Runde dauert 26 statt 12 Wochen. Der Weg wächst im gleichen Verhältnis mit (132 statt 60 Felder),
-- sonst wären alle nach der Hälfte im Ziel und der Schweinehund (3 Felder pro Woche, am Ende Feld 78) liefe darüber hinaus.
-- Je Art neun besondere Felder. Gilt für neue Runden und für Runden, die noch nicht begonnen haben.
update public.game_settings set config = config || '{"weeks": 26, "fields": 132, "special": {
  "8": "bridge", "20": "bridge", "38": "bridge", "50": "bridge", "68": "bridge", "80": "bridge", "98": "bridge", "110": "bridge", "122": "bridge",
  "4": "task", "16": "task", "30": "task", "42": "task", "60": "task", "72": "task", "86": "task", "103": "task", "115": "task",
  "12": "gift", "25": "gift", "34": "gift", "55": "gift", "64": "gift", "76": "gift", "92": "gift", "106": "gift", "127": "gift"}}';
update public.rounds r set config = r.config || jsonb_build_object('weeks', s.config->'weeks', 'fields', s.config->'fields', 'special', s.config->'special'),
    end_date = r.start_date + (s.config->>'weeks')::int * 7 - 1
  from public.game_settings s where r.start_date > private.heute();
