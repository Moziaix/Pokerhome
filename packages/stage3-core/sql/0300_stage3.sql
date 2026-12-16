-- Stufe 3: Turniere, Saison-Ligen, Quiz-Fortschritt (Supabase / Postgres)
-- VORSCHLAG: wird beim Zusammenführen mit Stufe 1 (supabase/migrations) an deren
-- Tabellen angepasst. Annahmen: public.profiles(id uuid) und public.groups(id uuid)
-- sowie public.group_members(group_id, user_id) existieren aus Stufe 1.
-- Grundregel: Punkte/Spielgeld hier haben KEINE Verbindung zur Schulden-Abrechnung.

create table if not exists public.leagues (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  name text not null,
  starts_at date not null,
  ends_at date not null,
  formula text not null default 'f1' check (formula in ('f1','linear','sqrt')),
  best_of int not null default 0,
  knockout_bonus numeric not null default 0,
  participation_points numeric not null default 0,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  check (ends_at >= starts_at)
);

create table if not exists public.tournaments (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  league_id uuid references public.leagues(id) on delete set null,
  name text not null,
  variant text not null default 'holdem' check (variant in ('holdem','omaha','omaha5')),
  starting_stack int not null,
  buy_in int not null default 0,          -- Spielgeld
  structure jsonb not null,               -- BlindLevel[]
  max_per_table int not null default 9,
  rebuy_until_level int not null default 0,
  max_rebuys int not null default 0,
  status text not null default 'registering' check (status in ('registering','running','finished')),
  started_at timestamptz,
  finished_at timestamptz,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.tournament_entries (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  rebuys int not null default 0,
  place int,
  knockouts int not null default 0,
  prize int not null default 0,
  busted_at timestamptz,
  primary key (tournament_id, player_id)
);

-- Ergebnisse, die in eine Liga zählen (aus Turnieren ODER Home-Games aus Stufe 1)
create table if not exists public.league_results (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references public.leagues(id) on delete cascade,
  game_kind text not null check (game_kind in ('tournament','homegame','online')),
  game_ref uuid,                          -- tournaments.id oder Home-Game-Session-ID
  played_at date not null,
  player_id uuid not null references public.profiles(id) on delete cascade,
  place int not null check (place >= 1),
  knockouts int not null default 0,
  unique (league_id, game_ref, player_id)
);

create table if not exists public.quiz_progress (
  player_id uuid primary key references public.profiles(id) on delete cascade,
  boxes jsonb not null default '{}'::jsonb,
  total_answered int not null default 0,
  total_correct int not null default 0,
  best_streak int not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.quiz_scores (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.profiles(id) on delete cascade,
  group_id uuid references public.groups(id) on delete cascade, -- für Gruppen-Bestenliste
  score int not null,
  correct int not null,
  total int not null,
  played_at timestamptz not null default now()
);

-- Row Level Security: Mitglieder einer Gruppe sehen Ligen/Turniere/Ergebnisse ihrer Gruppe
alter table public.leagues enable row level security;
alter table public.tournaments enable row level security;
alter table public.tournament_entries enable row level security;
alter table public.league_results enable row level security;
alter table public.quiz_progress enable row level security;
alter table public.quiz_scores enable row level security;

create or replace function public.is_group_member(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.group_members m where m.group_id = g and m.user_id = auth.uid());
$$;

create policy leagues_read on public.leagues for select using (public.is_group_member(group_id));
create policy leagues_write on public.leagues for all using (public.is_group_member(group_id)) with check (public.is_group_member(group_id));
create policy tournaments_read on public.tournaments for select using (public.is_group_member(group_id));
create policy tournaments_write on public.tournaments for all using (public.is_group_member(group_id)) with check (public.is_group_member(group_id));
create policy entries_read on public.tournament_entries for select using (
  public.is_group_member((select group_id from public.tournaments t where t.id = tournament_id)));
create policy entries_self_register on public.tournament_entries for insert with check (player_id = auth.uid());
-- Platzierungen/Preise schreibt nur der Spielserver (service_role, umgeht RLS).
create policy results_read on public.league_results for select using (
  public.is_group_member((select group_id from public.leagues l where l.id = league_id)));
create policy quiz_progress_own on public.quiz_progress for all using (player_id = auth.uid()) with check (player_id = auth.uid());
create policy quiz_scores_read on public.quiz_scores for select using (
  player_id = auth.uid() or (group_id is not null and public.is_group_member(group_id)));
create policy quiz_scores_insert on public.quiz_scores for insert with check (player_id = auth.uid());
