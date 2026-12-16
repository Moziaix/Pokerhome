-- Stufe 3: Turniere (Spielgeld), Saison-Ligen (Punkte), Quiz-Fortschritt.
-- Setzt Stufe 1 voraus (profiles, groups, group_members, is_group_member, is_group_admin).
--
-- GRUNDREGEL: Nichts hier hat eine Verbindung zum Schulden-Zähler (settlements, game_sessions,
-- session_players, session_buy_ins). Turnier-Preise sind Spielgeld, Liga-Werte sind Punkte.
-- Home-Game-Abende kommen nur als manuell eingetragene PLATZIERUNG in eine Liga, nie als Betrag.

-- ---------------------------------------------------------------------------
-- Turniere: geschrieben nur vom Spielserver (Service-Role), gelesen von der App
-- ---------------------------------------------------------------------------
create table if not exists public.league_seasons (
  id                   uuid primary key default gen_random_uuid(),
  group_id             uuid not null references public.groups(id) on delete cascade,
  name                 text not null check (char_length(name) between 1 and 60),
  starts_on            date not null,
  ends_on              date not null,
  -- f1: 25-18-15-12-10-8-6-4-2-1 | linear: n - Platz + 1 | sqrt: 10*sqrt(n)/sqrt(Platz)
  formula              text not null default 'f1' check (formula in ('f1', 'linear', 'sqrt')),
  best_of              integer not null default 0 check (best_of >= 0),       -- 0 = alle Abende zählen
  knockout_bonus       numeric(6,1) not null default 0 check (knockout_bonus >= 0),
  participation_points numeric(6,1) not null default 0 check (participation_points >= 0),
  created_by           uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at           timestamptz not null default now(),
  check (ends_on >= starts_on)
);
create index if not exists league_seasons_group_idx on public.league_seasons (group_id, starts_on desc);

create table if not exists public.tournaments (
  id                   uuid primary key,
  room_id              text not null,
  group_id             uuid references public.groups(id) on delete set null,
  league_season_id     uuid references public.league_seasons(id) on delete set null,
  name                 text not null,
  variant              text not null default 'holdem' check (variant in ('holdem', 'omaha', 'omaha5')),
  starting_stack_chips bigint not null,
  buy_in_chips         bigint not null default 0,
  prize_pool_chips     bigint not null default 0,
  entrants             integer not null,
  structure            jsonb not null,
  started_at           timestamptz not null,
  finished_at          timestamptz not null,
  created_at           timestamptz not null default now()
);
create index if not exists tournaments_group_idx on public.tournaments (group_id, finished_at desc);

create table if not exists public.tournament_results (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  display_name  text not null,
  place         integer not null check (place >= 1),
  prize_chips   bigint not null default 0,
  rebuys        integer not null default 0,
  knockouts     integer not null default 0,
  primary key (tournament_id, user_id)
);
create index if not exists tournament_results_user_idx on public.tournament_results (user_id);

-- ---------------------------------------------------------------------------
-- Liga-Ergebnisse: eine Zeile pro Spieler und Abend/Turnier (nur Platzierung!)
-- ---------------------------------------------------------------------------
create table if not exists public.league_results (
  id         uuid primary key default gen_random_uuid(),
  season_id  uuid not null references public.league_seasons(id) on delete cascade,
  -- tournament: vom Spielserver | manual: vom Gruppen-Admin eingetragen (z. B. Home-Game-Abend)
  source     text not null check (source in ('tournament', 'manual')),
  -- tournaments.id bzw. frei gewählte ID des Abends (gleiche ID = gleicher Abend)
  source_id  uuid not null,
  played_on  date not null,
  member_id  uuid not null references public.group_members(id) on delete cascade,
  place      integer not null check (place >= 1),
  entrants   integer not null check (entrants >= place),
  knockouts  integer not null default 0 check (knockouts >= 0),
  created_at timestamptz not null default now(),
  unique (season_id, source_id, member_id)
);
create index if not exists league_results_season_idx on public.league_results (season_id);

-- Mitglied muss zur Gruppe der Saison gehören
create or replace function public.league_results_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.league_seasons s
    join public.group_members m on m.group_id = s.group_id
    where s.id = new.season_id and m.id = new.member_id
  ) then
    raise exception 'Spieler gehört nicht zur Gruppe dieser Liga';
  end if;
  return new;
end;
$$;
drop trigger if exists league_results_guard on public.league_results;
create trigger league_results_guard before insert or update on public.league_results
  for each row execute function public.league_results_guard();

create or replace function public.league_season_group(p_season_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$ select group_id from public.league_seasons where id = p_season_id $$;

-- Punkte für einen Platz (gleiche Regeln wie packages/stage3-core/src/league)
create or replace function public.league_points(p_place integer, p_entrants integer, p_formula text)
returns numeric
language sql
immutable
set search_path = ''
as $$
  select case
    when p_place < 1 or p_place > p_entrants then 0
    when p_formula = 'f1' then coalesce((array[25,18,15,12,10,8,6,4,2,1])[p_place], 0)
    when p_formula = 'linear' then p_entrants - p_place + 1
    when p_formula = 'sqrt' then round(10 * sqrt(p_entrants::numeric) / sqrt(p_place::numeric), 1)
    else 0
  end::numeric
$$;

-- Tabelle einer Saison. Gleichstand an einem Abend: Punkte der belegten Plätze werden gemittelt.
-- Tiebreak: Punkte, Siege, Podien, Ø-Platz.
create or replace function public.league_standings(p_season_id uuid)
returns table (
  member_id uuid,
  display_name text,
  user_id uuid,
  points numeric,
  games_played integer,
  counted_games integer,
  wins integer,
  podiums integer,
  best_place integer,
  average_place numeric,
  knockouts integer,
  rank integer
)
language sql
stable
security invoker
set search_path = ''
as $$
  with s as (
    select * from public.league_seasons where id = p_season_id
  ),
  r as (
    select lr.*,
      count(*) over (partition by lr.source_id, lr.place) as tied
    from public.league_results lr, s
    where lr.season_id = s.id and lr.played_on between s.starts_on and s.ends_on
  ),
  scored as (
    select r.member_id, r.place, r.knockouts,
      (select avg(public.league_points(p, r.entrants, s.formula))
         from generate_series(r.place, r.place + r.tied::int - 1) p)
        + s.participation_points + r.knockouts * s.knockout_bonus as score
    from r, s
  ),
  ranked as (
    select sc.*, row_number() over (partition by sc.member_id order by sc.score desc) as n
    from scored sc
  ),
  agg as (
    select ra.member_id,
      round(sum(ra.score) filter (where s.best_of = 0 or ra.n <= s.best_of), 1) as points,
      count(*)::int as games_played,
      count(*) filter (where s.best_of = 0 or ra.n <= s.best_of)::int as counted_games,
      count(*) filter (where ra.place = 1)::int as wins,
      count(*) filter (where ra.place <= 3)::int as podiums,
      min(ra.place)::int as best_place,
      round(avg(ra.place), 2) as average_place,
      sum(ra.knockouts)::int as knockouts
    from ranked ra, s
    group by ra.member_id
  )
  select a.member_id, m.display_name, m.user_id, a.points, a.games_played, a.counted_games,
    a.wins, a.podiums, a.best_place, a.average_place, a.knockouts,
    (rank() over (order by a.points desc, a.wins desc, a.podiums desc, a.average_place asc))::int as rank
  from agg a
  join public.group_members m on m.id = a.member_id
  order by rank, m.display_name
$$;

-- ---------------------------------------------------------------------------
-- Quiz
-- ---------------------------------------------------------------------------
create table if not exists public.quiz_progress (
  user_id        uuid primary key references public.profiles(id) on delete cascade default auth.uid(),
  boxes          jsonb not null default '{}'::jsonb,   -- Frage-ID -> Leitner-Box 1..5
  total_answered integer not null default 0,
  total_correct  integer not null default 0,
  best_streak    integer not null default 0,
  updated_at     timestamptz not null default now()
);

create table if not exists public.quiz_scores (
  id        uuid primary key default gen_random_uuid(),
  user_id   uuid not null references public.profiles(id) on delete cascade default auth.uid(),
  group_id  uuid references public.groups(id) on delete cascade,  -- für die Gruppen-Bestenliste
  score     integer not null check (score >= 0),
  correct   integer not null check (correct >= 0),
  total     integer not null check (total >= correct),
  played_at timestamptz not null default now()
);
create index if not exists quiz_scores_group_idx on public.quiz_scores (group_id, score desc);

-- ---------------------------------------------------------------------------
-- Rechte
-- ---------------------------------------------------------------------------
alter table public.league_seasons     enable row level security;
alter table public.tournaments        enable row level security;
alter table public.tournament_results enable row level security;
alter table public.league_results     enable row level security;
alter table public.quiz_progress      enable row level security;
alter table public.quiz_scores        enable row level security;

create or replace function public.is_tournament_visible(p_tournament_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tournaments t
    where t.id = p_tournament_id
      and (public.is_group_member(t.group_id)
           or exists (select 1 from public.tournament_results r where r.tournament_id = t.id and r.user_id = auth.uid()))
  );
$$;

drop policy if exists "Turniere sehen" on public.tournaments;
create policy "Turniere sehen" on public.tournaments for select to authenticated
  using (public.is_tournament_visible(id));
drop policy if exists "Turnierergebnisse sehen" on public.tournament_results;
create policy "Turnierergebnisse sehen" on public.tournament_results for select to authenticated
  using (public.is_tournament_visible(tournament_id));

drop policy if exists "Ligen sehen" on public.league_seasons;
create policy "Ligen sehen" on public.league_seasons for select to authenticated
  using (public.is_group_member(group_id));
drop policy if exists "Ligen anlegen" on public.league_seasons;
create policy "Ligen anlegen" on public.league_seasons for insert to authenticated
  with check (public.is_group_admin(group_id));
drop policy if exists "Ligen ändern" on public.league_seasons;
create policy "Ligen ändern" on public.league_seasons for update to authenticated
  using (public.is_group_admin(group_id)) with check (public.is_group_admin(group_id));
drop policy if exists "Ligen löschen" on public.league_seasons;
create policy "Ligen löschen" on public.league_seasons for delete to authenticated
  using (public.is_group_admin(group_id));

drop policy if exists "Liga-Ergebnisse sehen" on public.league_results;
create policy "Liga-Ergebnisse sehen" on public.league_results for select to authenticated
  using (public.is_group_member(public.league_season_group(season_id)));
drop policy if exists "Liga-Ergebnisse eintragen" on public.league_results;
create policy "Liga-Ergebnisse eintragen" on public.league_results for insert to authenticated
  with check (source = 'manual' and public.is_group_admin(public.league_season_group(season_id)));
drop policy if exists "Liga-Ergebnisse korrigieren" on public.league_results;
create policy "Liga-Ergebnisse korrigieren" on public.league_results for update to authenticated
  using (source = 'manual' and public.is_group_admin(public.league_season_group(season_id)))
  with check (source = 'manual' and public.is_group_admin(public.league_season_group(season_id)));
drop policy if exists "Liga-Ergebnisse löschen" on public.league_results;
create policy "Liga-Ergebnisse löschen" on public.league_results for delete to authenticated
  using (source = 'manual' and public.is_group_admin(public.league_season_group(season_id)));

drop policy if exists "Eigener Quiz-Fortschritt" on public.quiz_progress;
create policy "Eigener Quiz-Fortschritt" on public.quiz_progress for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "Quiz-Punkte sehen" on public.quiz_scores;
create policy "Quiz-Punkte sehen" on public.quiz_scores for select to authenticated
  using (user_id = auth.uid() or (group_id is not null and public.is_group_member(group_id)));
drop policy if exists "Quiz-Punkte eintragen" on public.quiz_scores;
create policy "Quiz-Punkte eintragen" on public.quiz_scores for insert to authenticated
  with check (user_id = auth.uid() and (group_id is null or public.is_group_member(group_id)));

grant select on public.tournaments, public.tournament_results to authenticated;
grant select, insert, update, delete on public.league_seasons, public.league_results to authenticated;
grant select, insert, update on public.quiz_progress to authenticated;
grant select, insert on public.quiz_scores to authenticated;
grant execute on function public.league_standings(uuid), public.league_points(integer, integer, text) to authenticated;
