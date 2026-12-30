-- Vier statt zwei Joker pro Runde, passend zur längeren Runde.
-- Gilt für neue Runden und für Runden, die noch nicht begonnen haben.
update public.game_settings set config = config || '{"jokers": 4}';
update public.rounds set config = config || '{"jokers": 4}' where start_date > private.heute();
