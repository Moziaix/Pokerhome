-- Stufe 2: Online-Tisch mit Spielgeld – Handverlauf und Online-Statistik
-- Setzt das Stufe-1-Schema voraus (profiles, groups, group_members, is_group_member).
--
-- GRUNDREGEL: Diese Tabellen enthalten ausschließlich SPIELGELD vom Online-Tisch.
-- Sie haben absichtlich KEINE Verbindung (keine Fremdschlüssel, keine Views, keine Trigger)
-- zum Home-Game-Zähler bzw. zur Schulden-Abrechnung aus Stufe 1. Bitte so lassen.
--
-- Geschrieben wird nur vom Spielserver (Service-Role-Key, umgeht RLS).
-- Gelesen wird von der App mit dem Benutzer-Token (RLS aktiv).

create table if not exists public.online_hands (
  id            uuid primary key,
  room_id       text        not null,
  group_id      uuid references public.groups(id) on delete set null,  -- nur zum Einladen/Filtern, nie für Geld
  hand_number   integer     not null,
  started_at    timestamptz not null,
  ended_at      timestamptz not null,
  small_blind_chips bigint  not null,
  big_blind_chips   bigint  not null,
  ante_chips        bigint  not null default 0,
  board         text[]      not null default '{}',
  total_pot_chips bigint    not null,
  -- Kompletter Verlauf ohne verdeckte Handkarten (nur Showdown-Karten sichtbar)
  history       jsonb       not null,
  created_at    timestamptz not null default now()
);

create table if not exists public.online_hand_players (
  hand_id            uuid    not null references public.online_hands(id) on delete cascade,
  user_id            uuid    not null references public.profiles(id) on delete cascade,
  group_id           uuid references public.groups(id) on delete set null,
  seat               smallint not null,
  display_name       text    not null,
  start_stack_chips  bigint  not null,
  end_stack_chips    bigint  not null,
  net_chips          bigint  not null,  -- Spielgeld-Gewinn/-Verlust dieser Hand
  vpip               boolean not null,  -- freiwillig Geld in den Pot preflop
  pfr                boolean not null,  -- preflop erhöht
  won                boolean not null,
  went_to_showdown   boolean not null,
  won_at_showdown    boolean not null,
  amount_won_chips   bigint  not null default 0,
  played_at          timestamptz not null,
  primary key (hand_id, user_id)
);

-- Eigene Handkarten getrennt, damit niemand fremde verdeckte Karten lesen kann
create table if not exists public.online_hand_hole_cards (
  hand_id  uuid not null references public.online_hands(id) on delete cascade,
  user_id  uuid not null references public.profiles(id) on delete cascade,
  cards    text[] not null,
  primary key (hand_id, user_id)
);

create index if not exists online_hand_players_user_idx  on public.online_hand_players (user_id, played_at desc);
create index if not exists online_hand_players_group_idx on public.online_hand_players (group_id, played_at desc);
create index if not exists online_hands_group_idx        on public.online_hands (group_id, ended_at desc);

-- Hilfsfunktion ohne RLS-Rekursion: war der aktuelle Nutzer an der Hand beteiligt?
create or replace function public.is_online_hand_participant(p_hand_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.online_hand_players
    where hand_id = p_hand_id and user_id = auth.uid()
  );
$$;

alter table public.online_hands           enable row level security;
alter table public.online_hand_players    enable row level security;
alter table public.online_hand_hole_cards enable row level security;

-- Handverlauf: nur Hände, an denen man selbst teilgenommen hat
drop policy if exists "Teilnehmer lesen Hände" on public.online_hands;
create policy "Teilnehmer lesen Hände" on public.online_hands
  for select to authenticated
  using (public.is_online_hand_participant(id));

drop policy if exists "Teilnehmer lesen Mitspieler" on public.online_hand_players;
create policy "Teilnehmer lesen Mitspieler" on public.online_hand_players
  for select to authenticated
  using (public.is_online_hand_participant(hand_id));

drop policy if exists "Nur eigene Handkarten" on public.online_hand_hole_cards;
create policy "Nur eigene Handkarten" on public.online_hand_hole_cards
  for select to authenticated
  using (user_id = auth.uid());

-- Online-Statistik pro Spieler (und optional pro Gruppe).
-- security_invoker: man sieht Statistik nur aus Händen, an denen man selbst beteiligt war.
create or replace view public.online_player_stats
with (security_invoker = true) as
select
  user_id,
  group_id,
  max(display_name)                                       as display_name,
  count(*)                                                as hands_played,
  count(*) filter (where won)                             as hands_won,
  round(100.0 * count(*) filter (where vpip) / count(*), 1)  as vpip_pct,
  round(100.0 * count(*) filter (where pfr)  / count(*), 1)  as pfr_pct,
  count(*) filter (where went_to_showdown)                as showdowns,
  count(*) filter (where won_at_showdown)                 as showdowns_won,
  sum(net_chips)                                          as net_chips,
  max(amount_won_chips)                                   as biggest_pot_won_chips,
  max(played_at)                                          as last_played_at
from public.online_hand_players
group by user_id, group_id;

grant select on public.online_hands, public.online_hand_players, public.online_hand_hole_cards, public.online_player_stats to authenticated;
