-- Nur für den Weg zurück zur Tagebuch-App: gibt ihr die alten Rechte wieder.
-- Spieldaten bleiben dabei erhalten.
grant select, update (challenge_start)       on public.settings     to anon;
grant select, insert, update (name)          on public.participants to anon;
grant select, insert, update                 on public.exercises    to anon;
grant select, insert, update, delete         on public.sessions     to anon;
grant select, insert, delete                 on public.tests        to anon;
grant select, insert, update, delete         on public.test_values  to anon;
grant execute on function public.code_ok() to anon, authenticated;
