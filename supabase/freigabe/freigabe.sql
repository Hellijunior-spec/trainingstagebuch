-- ERST NACH DER FREIGABE AUSFÜHREN. Löscht nichts.
-- Schließt den alten, nur per Gruppencode geschützten Zugang und startet Runde 1.
revoke all on public.settings, public.participants, public.exercises,
              public.sessions, public.tests, public.test_values from anon, authenticated;
revoke execute on function public.code_ok() from anon, authenticated;
update public.groups set first_start = private.montag(private.heute()) + 7 where first_start is null;
