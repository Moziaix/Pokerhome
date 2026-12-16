-- Smoke-Test für Stufe 2 (Online-Handverlauf, Spielgeld). Lokal: supabase/tests/run_local.sh
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', 'dora@example.com', '{"display_name":"Dora"}'),
  ('00000000-0000-0000-0000-0000000000e1', 'emil@example.com', '{"display_name":"Emil"}'),
  ('00000000-0000-0000-0000-0000000000f1', 'fritz@example.com', '{"display_name":"Fritz"}');

-- Der Spielserver schreibt mit dem Service-Role-Key (hier: als Superuser)
insert into public.online_hands (id, room_id, hand_number, started_at, ended_at,
  small_blind_chips, big_blind_chips, board, total_pot_chips, history)
values ('aaaaaaaa-0000-0000-0000-000000000001', 'raum1', 1, now(), now(), 5, 10,
  '{2s,7h,9c,Jd,3s}', 40, '{"handNumber":1}');
insert into public.online_hand_players (hand_id, user_id, seat, display_name,
  start_stack_chips, end_stack_chips, net_chips, vpip, pfr, won, went_to_showdown, won_at_showdown,
  amount_won_chips, played_at)
values
  ('aaaaaaaa-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000d1', 0, 'Dora', 1000, 1020, 20, true, true, true, true, true, 40, now()),
  ('aaaaaaaa-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000e1', 1, 'Emil', 1000, 980, -20, true, false, false, true, false, 0, now());
insert into public.online_hand_hole_cards (hand_id, user_id, cards) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000d1', '{As,Ad}'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000e1', '{Kc,Kd}');

set role authenticated;

-- Dora sieht die Hand, beide Mitspieler, aber nur ihre eigenen Karten
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000d1', false);
select count(*) = 1 as hand_ok from public.online_hands \gset
\if :hand_ok \else \echo 'FEHLER: Teilnehmer sieht Hand nicht' \quit \endif
select count(*) = 2 as mitspieler_ok from public.online_hand_players \gset
\if :mitspieler_ok \else \echo 'FEHLER: Mitspieler' \quit \endif
select array_agg(cards[1]) = '{As}' as karten_ok from public.online_hand_hole_cards \gset
\if :karten_ok \else \echo 'FEHLER: fremde Handkarten sichtbar' \quit \endif
select net_chips = 20 and vpip_pct = 100.0 and hands_won = 1 as stats_ok
  from public.online_player_stats where user_id = auth.uid() \gset
\if :stats_ok \else \echo 'FEHLER: Statistik' \quit \endif

-- Fritz war nicht dabei und sieht nichts
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f1', false);
select (select count(*) from public.online_hands) + (select count(*) from public.online_hand_players)
     + (select count(*) from public.online_player_stats) = 0 as fremd_ok \gset
\if :fremd_ok \else \echo 'FEHLER: Fremder sieht Online-Hände' \quit \endif

-- App-Nutzer dürfen nichts schreiben (nur der Server)
\set ON_ERROR_STOP off
insert into public.online_hand_players (hand_id, user_id, seat, display_name, start_stack_chips,
  end_stack_chips, net_chips, vpip, pfr, won, went_to_showdown, won_at_showdown, played_at)
values ('aaaaaaaa-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000f1', 2, 'Fritz',
  0, 999999, 999999, false, false, true, false, false, now());
\set ON_ERROR_STOP on
reset role;
select count(*) = 0 as schreiben_ok from public.online_hand_players
  where user_id = '00000000-0000-0000-0000-0000000000f1' \gset
\if :schreiben_ok \else \echo 'FEHLER: Nutzer kann Online-Hände schreiben' \quit \endif

\echo 'Stufe 2: ALLE TESTS OK'
