-- Smoke-Test für das Stufe-1-Schema (lokal: siehe supabase/tests/README.md).
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'anna@example.com', '{"display_name":"Anna"}'),
  ('00000000-0000-0000-0000-00000000000b', 'ben@example.com', '{}'),
  ('00000000-0000-0000-0000-00000000000c', 'fremd@example.com', '{}');

set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
select id as gid, invite_code from public.create_group('Donnerstagsrunde') \gset
insert into public.group_members (group_id, display_name) values (:'gid', 'Gast Chris');

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000b', false);
select public.join_group_by_code(lower(:'invite_code'));
select count(*) = 3 as drei_mitglieder from public.group_members where group_id = :'gid' \gset
\if :drei_mitglieder \else \echo 'FEHLER: Mitglieder' \quit \endif

-- Fremder sieht nichts
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000c', false);
select count(*) = 0 as fremd_ok from public.groups \gset
\if :fremd_ok \else \echo 'FEHLER: Fremder sieht Gruppe' \quit \endif

-- Abend: Anna 20+20, Ben 20, Chris 20 = 80. Endstände: Anna 10, Ben 50, Chris 20.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
insert into public.game_sessions (group_id, created_by) values (:'gid', auth.uid()) returning id as sid \gset
insert into public.session_players (session_id, member_id)
  select :'sid', id from public.group_members where group_id = :'gid';
insert into public.session_buy_ins (session_player_id, amount_cents)
  select id, 2000 from public.session_players where session_id = :'sid';
insert into public.session_buy_ins (session_player_id, kind, amount_cents)
  select sp.id, 'rebuy', 2000 from public.session_players sp join public.group_members m on m.id = sp.member_id
  where sp.session_id = :'sid' and m.display_name = 'Anna';

select sp.id as anna_sp, m.id as anna_m from public.session_players sp join public.group_members m on m.id = sp.member_id where sp.session_id = :'sid' and m.display_name = 'Anna' \gset
select sp.id as ben_sp, m.id as ben_m from public.session_players sp join public.group_members m on m.id = sp.member_id where sp.session_id = :'sid' and m.display_name = 'ben' \gset
select sp.id as chris_sp from public.session_players sp join public.group_members m on m.id = sp.member_id where sp.session_id = :'sid' and m.display_name = 'Gast Chris' \gset

-- Falsche Summe muss scheitern
\set ON_ERROR_STOP off
select public.finish_session(:'sid',
  jsonb_build_array(jsonb_build_object('session_player_id', :'anna_sp', 'cash_out_cents', 0),
                    jsonb_build_object('session_player_id', :'ben_sp', 'cash_out_cents', 5000),
                    jsonb_build_object('session_player_id', :'chris_sp', 'cash_out_cents', 2000)),
  '[]'::jsonb);
\set ON_ERROR_STOP on
select status = 'running' as noch_offen from public.game_sessions where id = :'sid' \gset
\if :noch_offen \else \echo 'FEHLER: falsche Summe akzeptiert' \quit \endif

select public.finish_session(:'sid',
  jsonb_build_array(jsonb_build_object('session_player_id', :'anna_sp', 'cash_out_cents', 1000),
                    jsonb_build_object('session_player_id', :'ben_sp', 'cash_out_cents', 5000),
                    jsonb_build_object('session_player_id', :'chris_sp', 'cash_out_cents', 2000)),
  jsonb_build_array(jsonb_build_object('from_member_id', :'anna_m', 'to_member_id', :'ben_m', 'amount_cents', 3000)));

select (select net_cents from public.session_results where member_id = :'anna_m') = -3000 as net_ok \gset
\if :net_ok \else \echo 'FEHLER: Statistik' \quit \endif

-- Ben markiert als bezahlt, darf Betrag nicht ändern
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000b', false);
update public.settlements set paid_at = now() where session_id = :'sid';
\set ON_ERROR_STOP off
update public.settlements set amount_cents = 1 where session_id = :'sid';
update public.group_members set role = 'admin' where user_id = auth.uid();
\set ON_ERROR_STOP on
select amount_cents = 3000 and paid_marked_by = auth.uid() as paid_ok from public.settlements where session_id = :'sid' \gset
\if :paid_ok \else \echo 'FEHLER: Settlement' \quit \endif
select role = 'member' as role_ok from public.group_members where user_id = auth.uid() \gset
\if :role_ok \else \echo 'FEHLER: Rolle selbst geändert' \quit \endif

-- Abgeschlossener Abend: keine Buy-ins mehr
\set ON_ERROR_STOP off
insert into public.session_buy_ins (session_player_id, amount_cents) values (:'ben_sp', 100);
\set ON_ERROR_STOP on
select count(*) = 4 as locked_ok from public.session_buy_ins b join public.session_players sp on sp.id = b.session_player_id where sp.session_id = :'sid' \gset
\if :locked_ok \else \echo 'FEHLER: Buy-in nach Abschluss' \quit \endif

\echo 'ALLE TESTS OK'
