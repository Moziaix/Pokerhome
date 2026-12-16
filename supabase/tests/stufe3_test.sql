-- Smoke-Test für Stufe 3 (Turniere, Ligen, Quiz). Lokal: supabase/tests/run_local.sh
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000003a1', 'gina@example.com', '{"display_name":"Gina"}'),
  ('00000000-0000-0000-0000-0000000003b1', 'hans@example.com', '{"display_name":"Hans"}'),
  ('00000000-0000-0000-0000-0000000003c1', 'ida@example.com', '{"display_name":"Ida"}');

set role authenticated;
-- Gina gründet die Gruppe (Admin), Hans tritt bei, Gast "Jo" ohne Konto
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003a1', false);
select id as gid, invite_code from public.create_group('Ligarunde') \gset
insert into public.group_members (group_id, display_name) values (:'gid', 'Jo');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003b1', false);
select public.join_group_by_code(:'invite_code');

select id as gina from public.group_members where group_id = :'gid' and display_name = 'Gina' \gset
select id as hans from public.group_members where group_id = :'gid' and user_id = '00000000-0000-0000-0000-0000000003b1' \gset
select id as jo from public.group_members where group_id = :'gid' and display_name = 'Jo' \gset

-- Hans (kein Admin) darf keine Liga anlegen
\set ON_ERROR_STOP off
insert into public.league_seasons (group_id, name, starts_on, ends_on) values (:'gid', 'Hack', '2027-01-01', '2027-12-31');
\set ON_ERROR_STOP on
select count(*) = 0 as liga_hans_ok from public.league_seasons \gset
\if :liga_hans_ok \else \echo 'FEHLER: Nicht-Admin legt Liga an' \quit \endif

-- Gina legt Saison an und trägt drei Abende ein (wie im TypeScript-Test: 68 / 58 / 48)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003a1', false);
insert into public.league_seasons (group_id, name, starts_on, ends_on) values (:'gid', 'Saison 2027', '2027-01-01', '2027-12-31')
  returning id as sid \gset
insert into public.league_results (season_id, source, source_id, played_on, member_id, place, entrants) values
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000001', '2027-01-10', :'gina', 1, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000001', '2027-01-10', :'hans', 2, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000001', '2027-01-10', :'jo',   3, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000002', '2027-02-10', :'hans', 1, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000002', '2027-02-10', :'gina', 2, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000002', '2027-02-10', :'jo',   3, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000003', '2027-03-10', :'gina', 1, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000003', '2027-03-10', :'jo',   2, 3),
  (:'sid', 'manual', '10000000-0000-0000-0000-000000000003', '2027-03-10', :'hans', 3, 3);
select string_agg(display_name || '=' || points || '#' || rank, ',' order by rank) = 'Gina=68.0#1,Hans=58.0#2,Jo=48.0#3' as tabelle_ok
  from public.league_standings(:'sid') \gset
\if :tabelle_ok \else \echo 'FEHLER: Liga-Tabelle' \quit \endif

-- Gleichstand an einem Abend: Punkte von Platz 1 und 2 werden geteilt (25+18)/2 = 21.5
insert into public.league_seasons (group_id, name, starts_on, ends_on) values (:'gid', 'Gleichstand', '2027-01-01', '2027-12-31')
  returning id as sid2 \gset
insert into public.league_results (season_id, source, source_id, played_on, member_id, place, entrants) values
  (:'sid2', 'manual', '20000000-0000-0000-0000-000000000001', '2027-05-05', :'gina', 1, 3),
  (:'sid2', 'manual', '20000000-0000-0000-0000-000000000001', '2027-05-05', :'hans', 1, 3),
  (:'sid2', 'manual', '20000000-0000-0000-0000-000000000001', '2027-05-05', :'jo',   3, 3);
select bool_and(points = 21.5 and rank = 1) as tie_ok from public.league_standings(:'sid2') where display_name in ('Gina', 'Hans') \gset
\if :tie_ok \else \echo 'FEHLER: Gleichstand' \quit \endif

-- Best-of 1: nur der beste Abend zählt
update public.league_seasons set best_of = 1 where id = :'sid';
select points = 25 and counted_games = 1 and games_played = 3 as bestof_ok from public.league_standings(:'sid') where display_name = 'Gina' \gset
\if :bestof_ok \else \echo 'FEHLER: Best-of' \quit \endif

-- Fremdes Mitglied darf nicht in die Liga
reset role;
insert into public.groups (name, created_by) values ('Andere', '00000000-0000-0000-0000-0000000003c1') returning id as other_gid \gset
insert into public.group_members (group_id, user_id, display_name, role) values (:'other_gid', '00000000-0000-0000-0000-0000000003c1', 'Ida', 'owner') returning id as ida \gset
set role authenticated;
\set ON_ERROR_STOP off
insert into public.league_results (season_id, source, source_id, played_on, member_id, place, entrants)
  values (:'sid', 'manual', '10000000-0000-0000-0000-000000000009', '2027-04-01', :'ida', 1, 2);
\set ON_ERROR_STOP on
select count(*) = 0 as fremd_liga_ok from public.league_results where member_id = :'ida' \gset
\if :fremd_liga_ok \else \echo 'FEHLER: Gruppenfremder Spieler in Liga' \quit \endif

-- Hans (Mitglied, kein Admin) sieht die Tabelle, darf aber nichts eintragen
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003b1', false);
select count(*) = 3 as hans_sieht_ok from public.league_standings(:'sid') \gset
\if :hans_sieht_ok \else \echo 'FEHLER: Mitglied sieht Tabelle nicht' \quit \endif
\set ON_ERROR_STOP off
insert into public.league_results (season_id, source, source_id, played_on, member_id, place, entrants)
  values (:'sid', 'manual', '10000000-0000-0000-0000-000000000008', '2027-04-01', :'hans', 1, 2);
\set ON_ERROR_STOP on
select count(*) = 0 as hans_schreibt_ok from public.league_results where source_id = '10000000-0000-0000-0000-000000000008' \gset
\if :hans_schreibt_ok \else \echo 'FEHLER: Nicht-Admin trägt Ergebnis ein' \quit \endif

-- Turnier (schreibt nur der Spielserver = hier Superuser)
reset role;
insert into public.tournaments (id, room_id, group_id, league_season_id, name, entrants, starting_stack_chips, structure, started_at, finished_at)
  values ('30000000-0000-0000-0000-000000000001', 'raum', :'gid', :'sid', 'Freitag', 2, 1000, '[]', now(), now());
insert into public.tournament_results (tournament_id, user_id, display_name, place, prize_chips, knockouts) values
  ('30000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000003a1', 'Gina', 1, 200, 1),
  ('30000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000003b1', 'Hans', 2, 0, 0);
insert into public.league_results (season_id, source, source_id, played_on, member_id, place, entrants, knockouts) values
  (:'sid', 'tournament', '30000000-0000-0000-0000-000000000001', '2027-04-01', :'gina', 1, 2, 1),
  (:'sid', 'tournament', '30000000-0000-0000-0000-000000000001', '2027-04-01', :'hans', 2, 2, 0);
set role authenticated;
select count(*) = 2 as turnier_hans_ok from public.tournament_results \gset
\if :turnier_hans_ok \else \echo 'FEHLER: Mitglied sieht Turnier nicht' \quit \endif

-- Ida (fremd) sieht weder Turnier noch Liga
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003c1', false);
select (select count(*) from public.tournaments) + (select count(*) from public.tournament_results)
     + (select count(*) from public.league_seasons where group_id = :'gid')
     + (select count(*) from public.league_results) = 0 as fremd_ok \gset
\if :fremd_ok \else \echo 'FEHLER: Fremde sieht Turnier/Liga' \quit \endif
-- und kann kein Turnier eintragen
\set ON_ERROR_STOP off
insert into public.tournaments (id, room_id, name, entrants, starting_stack_chips, structure, started_at, finished_at)
  values ('30000000-0000-0000-0000-000000000002', 'x', 'Fake', 1, 1, '[]', now(), now());
\set ON_ERROR_STOP on
reset role;
select count(*) = 1 as turnier_schreiben_ok from public.tournaments \gset
\if :turnier_schreiben_ok \else \echo 'FEHLER: Nutzer schreibt Turnier' \quit \endif
set role authenticated;

-- Quiz: eigener Fortschritt, Gruppen-Bestenliste
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003b1', false);
insert into public.quiz_progress (boxes, total_answered, total_correct) values ('{"hr-01":3}', 10, 8);
insert into public.quiz_scores (group_id, score, correct, total) values (:'gid', 120, 8, 10);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000003a1', false);
select (select count(*) from public.quiz_progress) = 0 and (select count(*) from public.quiz_scores) = 1 as quiz_ok \gset
\if :quiz_ok \else \echo 'FEHLER: Quiz-Rechte' \quit \endif
\set ON_ERROR_STOP off
insert into public.quiz_scores (user_id, score, correct, total) values ('00000000-0000-0000-0000-0000000003b1', 9999, 10, 10);
\set ON_ERROR_STOP on
select count(*) = 1 as quiz_fake_ok from public.quiz_scores \gset
\if :quiz_fake_ok \else \echo 'FEHLER: Quiz-Punkte für andere eingetragen' \quit \endif
reset role;

\echo 'Stufe 3: ALLE TESTS OK'
