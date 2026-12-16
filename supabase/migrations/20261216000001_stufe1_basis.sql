-- Stufe 1: Basis-Schema für Konto, Freundesgruppen und Home-Game-Zähler.
-- Konventionen (siehe docs/ARCHITEKTUR.md):
--   * Geldbeträge immer als bigint in Cent (*_cents).
--   * Jede Tabelle hat RLS aktiv; Zugriff nur für Mitglieder der Gruppe.
--   * Online-Spielgeld (Stufe 2) darf NIE in settlements/session_* landen.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Profile (1:1 zu auth.users)
-- ---------------------------------------------------------------------------
create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  avatar_url   text,
  created_at   timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''),
      split_part(coalesce(new.email, 'Spieler'), '@', 1)
    )
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Freundesgruppen
-- ---------------------------------------------------------------------------
create table public.groups (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 1 and 60),
  currency    text not null default 'EUR' check (currency ~ '^[A-Z]{3}$'),
  invite_code text not null unique
              default upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 8)),
  created_by  uuid not null references public.profiles (id),
  created_at  timestamptz not null default now()
);

-- Mitglieder: App-Nutzer (user_id gesetzt) oder Gäste ohne Konto (user_id null).
create table public.group_members (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.groups (id) on delete cascade,
  user_id      uuid references public.profiles (id) on delete set null,
  display_name text not null check (char_length(display_name) between 1 and 40),
  role         text not null default 'member' check (role in ('owner', 'admin', 'member')),
  created_at   timestamptz not null default now(),
  unique (group_id, user_id)
);
create index group_members_user_idx on public.group_members (user_id);

create or replace function public.is_group_member(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.group_members m
    where m.group_id = p_group_id and m.user_id = auth.uid()
  );
$$;

create or replace function public.is_group_admin(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.group_members m
    where m.group_id = p_group_id and m.user_id = auth.uid()
      and m.role in ('owner', 'admin')
  );
$$;

-- ---------------------------------------------------------------------------
-- Home-Game-Abende
-- ---------------------------------------------------------------------------
create table public.game_sessions (
  id                    uuid primary key default gen_random_uuid(),
  group_id              uuid not null references public.groups (id) on delete cascade,
  title                 text not null default 'Pokerabend' check (char_length(title) between 1 and 60),
  played_on             date not null default current_date,
  default_buy_in_cents  bigint not null default 2000 check (default_buy_in_cents > 0),
  status                text not null default 'running' check (status in ('running', 'finished')),
  created_by            uuid not null references public.profiles (id),
  created_at            timestamptz not null default now(),
  finished_at           timestamptz
);
create index game_sessions_group_idx on public.game_sessions (group_id, played_on desc);

create table public.session_players (
  id              uuid primary key default gen_random_uuid(),
  session_id      uuid not null references public.game_sessions (id) on delete cascade,
  member_id       uuid not null references public.group_members (id) on delete restrict,
  cash_out_cents  bigint check (cash_out_cents >= 0),
  created_at      timestamptz not null default now(),
  unique (session_id, member_id)
);

-- Buy-ins, Rebuys, Add-ons. Korrekturen = Zeile löschen (solange der Abend läuft).
create table public.session_buy_ins (
  id                uuid primary key default gen_random_uuid(),
  session_player_id uuid not null references public.session_players (id) on delete cascade,
  kind              text not null default 'buy_in' check (kind in ('buy_in', 'rebuy', 'add_on')),
  amount_cents      bigint not null check (amount_cents > 0),
  created_by        uuid not null default auth.uid() references public.profiles (id),
  created_at        timestamptz not null default now()
);
create index session_buy_ins_player_idx on public.session_buy_ins (session_player_id);

-- Abrechnung: wer zahlt wem. Reine Notiz, kein Zahlungsdienst.
create table public.settlements (
  id              uuid primary key default gen_random_uuid(),
  group_id        uuid not null references public.groups (id) on delete cascade,
  session_id      uuid not null references public.game_sessions (id) on delete cascade,
  from_member_id  uuid not null references public.group_members (id) on delete restrict,
  to_member_id    uuid not null references public.group_members (id) on delete restrict,
  amount_cents    bigint not null check (amount_cents > 0),
  paid_at         timestamptz,
  paid_marked_by  uuid references public.profiles (id),
  created_at      timestamptz not null default now(),
  check (from_member_id <> to_member_id)
);
create index settlements_group_idx on public.settlements (group_id, paid_at);

-- ---------------------------------------------------------------------------
-- Blind-Strukturen (gruppenweit gespeichert; Standardstrukturen liegen in der App)
-- ---------------------------------------------------------------------------
create table public.blind_structures (
  id          uuid primary key default gen_random_uuid(),
  group_id    uuid not null references public.groups (id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 60),
  -- [{"small":25,"big":50,"ante":0,"minutes":15,"is_break":false}, ...]
  levels      jsonb not null check (jsonb_typeof(levels) = 'array'),
  created_by  uuid not null default auth.uid() references public.profiles (id),
  created_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Lektionen: Inhalte liegen in der App, hier nur der Fortschritt.
-- ---------------------------------------------------------------------------
create table public.lesson_progress (
  user_id      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  lesson_id    text not null,
  completed_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

-- ---------------------------------------------------------------------------
-- Statistik-View: Ergebnis pro Spieler und abgeschlossenem Abend
-- ---------------------------------------------------------------------------
create view public.session_results
with (security_invoker = true)
as
select
  s.group_id,
  s.id                as session_id,
  s.played_on,
  sp.member_id,
  coalesce(sum(b.amount_cents), 0)::bigint                       as buy_in_cents,
  coalesce(sp.cash_out_cents, 0)::bigint                         as cash_out_cents,
  (coalesce(sp.cash_out_cents, 0) - coalesce(sum(b.amount_cents), 0))::bigint as net_cents
from public.game_sessions s
join public.session_players sp on sp.session_id = s.id
left join public.session_buy_ins b on b.session_player_id = sp.id
where s.status = 'finished'
group by s.group_id, s.id, s.played_on, sp.member_id, sp.cash_out_cents;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.profiles         enable row level security;
alter table public.groups           enable row level security;
alter table public.group_members    enable row level security;
alter table public.game_sessions    enable row level security;
alter table public.session_players  enable row level security;
alter table public.session_buy_ins  enable row level security;
alter table public.settlements      enable row level security;
alter table public.blind_structures enable row level security;
alter table public.lesson_progress  enable row level security;

-- Profile: eigenes Profil + Profile von Leuten aus gemeinsamen Gruppen.
create policy profiles_select on public.profiles for select to authenticated
  using (
    id = auth.uid() or exists (
      select 1 from public.group_members mine
      join public.group_members theirs on theirs.group_id = mine.group_id
      where mine.user_id = auth.uid() and theirs.user_id = profiles.id
    )
  );
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Gruppen: anlegen nur per RPC create_group, beitreten per join_group_by_code.
create policy groups_select on public.groups for select to authenticated
  using (public.is_group_member(id));
create policy groups_update on public.groups for update to authenticated
  using (public.is_group_admin(id)) with check (public.is_group_admin(id));
create policy groups_delete on public.groups for delete to authenticated
  using (exists (select 1 from public.group_members m
                 where m.group_id = groups.id and m.user_id = auth.uid() and m.role = 'owner'));

create policy members_select on public.group_members for select to authenticated
  using (public.is_group_member(group_id));
-- Gäste (ohne Konto) darf jedes Mitglied anlegen.
create policy members_insert_guest on public.group_members for insert to authenticated
  with check (public.is_group_member(group_id) and user_id is null and role = 'member');
-- Eigener Eintrag, Gäste (jedes Mitglied) oder alles (Admins).
create policy members_update on public.group_members for update to authenticated
  using (public.is_group_admin(group_id) or user_id = auth.uid()
         or (user_id is null and public.is_group_member(group_id)))
  with check (public.is_group_admin(group_id) or user_id = auth.uid()
              or (user_id is null and public.is_group_member(group_id)));
create policy members_delete on public.group_members for delete to authenticated
  using (public.is_group_admin(group_id) or user_id = auth.uid());

create policy sessions_select on public.game_sessions for select to authenticated
  using (public.is_group_member(group_id));
create policy sessions_insert on public.game_sessions for insert to authenticated
  with check (public.is_group_member(group_id) and created_by = auth.uid() and status = 'running');
create policy sessions_update on public.game_sessions for update to authenticated
  using (public.is_group_member(group_id) and status = 'running')
  with check (public.is_group_member(group_id));
create policy sessions_delete on public.game_sessions for delete to authenticated
  using (public.is_group_admin(group_id) or (created_by = auth.uid() and status = 'running'));

create or replace function public.session_group(p_session_id uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select group_id from public.game_sessions where id = p_session_id;
$$;

create or replace function public.session_is_running(p_session_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.game_sessions where id = p_session_id and status = 'running');
$$;

create policy players_select on public.session_players for select to authenticated
  using (public.is_group_member(public.session_group(session_id)));
create policy players_write on public.session_players for all to authenticated
  using (public.is_group_member(public.session_group(session_id)) and public.session_is_running(session_id))
  with check (
    public.is_group_member(public.session_group(session_id))
    and public.session_is_running(session_id)
    and exists (select 1 from public.group_members m
                where m.id = member_id and m.group_id = public.session_group(session_id))
  );

create or replace function public.player_session(p_player_id uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select session_id from public.session_players where id = p_player_id;
$$;

create policy buy_ins_select on public.session_buy_ins for select to authenticated
  using (public.is_group_member(public.session_group(public.player_session(session_player_id))));
create policy buy_ins_insert on public.session_buy_ins for insert to authenticated
  with check (
    public.is_group_member(public.session_group(public.player_session(session_player_id)))
    and public.session_is_running(public.player_session(session_player_id))
    and created_by = auth.uid()
  );
create policy buy_ins_delete on public.session_buy_ins for delete to authenticated
  using (
    public.is_group_member(public.session_group(public.player_session(session_player_id)))
    and public.session_is_running(public.player_session(session_player_id))
  );

-- Settlements entstehen nur per RPC finish_session; Mitglieder dürfen "bezahlt" setzen.
create policy settlements_select on public.settlements for select to authenticated
  using (public.is_group_member(group_id));
create policy settlements_update on public.settlements for update to authenticated
  using (public.is_group_member(group_id)) with check (public.is_group_member(group_id));

create policy blinds_select on public.blind_structures for select to authenticated
  using (public.is_group_member(group_id));
create policy blinds_write on public.blind_structures for all to authenticated
  using (public.is_group_member(group_id)) with check (public.is_group_member(group_id));

create policy lessons_own on public.lesson_progress for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Mitglieder: user_id nur per RPC änderbar, Rollen nur durch Admins.
create or replace function public.group_members_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user = 'authenticated' then
    if new.user_id is distinct from old.user_id or new.group_id <> old.group_id then
      raise exception 'Mitglied kann nicht umgehängt werden';
    end if;
    if new.role <> old.role and not public.is_group_admin(old.group_id) then
      raise exception 'Nur Admins dürfen Rollen ändern';
    end if;
    if new.role = 'owner' and old.role <> 'owner' then
      raise exception 'Besitzer kann nicht vergeben werden';
    end if;
  end if;
  return new;
end;
$$;
create trigger group_members_guard before update on public.group_members
  for each row execute function public.group_members_guard();

-- Nur paid_at/paid_marked_by an Settlements änderbar.
create or replace function public.settlements_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.group_id <> old.group_id or new.session_id <> old.session_id
     or new.from_member_id <> old.from_member_id or new.to_member_id <> old.to_member_id
     or new.amount_cents <> old.amount_cents then
    raise exception 'Abrechnung kann nur als bezahlt markiert werden';
  end if;
  new.paid_marked_by := case when new.paid_at is null then null else auth.uid() end;
  return new;
end;
$$;
create trigger settlements_guard before update on public.settlements
  for each row execute function public.settlements_guard();

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------
create or replace function public.create_group(p_name text, p_currency text default 'EUR')
returns public.groups
language plpgsql
security definer
set search_path = ''
as $$
declare
  g public.groups;
  v_name text;
begin
  if auth.uid() is null then raise exception 'Nicht angemeldet'; end if;
  select display_name into v_name from public.profiles where id = auth.uid();
  insert into public.groups (name, currency, created_by)
  values (trim(p_name), p_currency, auth.uid())
  returning * into g;
  insert into public.group_members (group_id, user_id, display_name, role)
  values (g.id, auth.uid(), v_name, 'owner');
  return g;
end;
$$;

create or replace function public.join_group_by_code(p_code text)
returns public.groups
language plpgsql
security definer
set search_path = ''
as $$
declare
  g public.groups;
  v_name text;
begin
  if auth.uid() is null then raise exception 'Nicht angemeldet'; end if;
  select * into g from public.groups where invite_code = upper(trim(p_code));
  if g.id is null then raise exception 'Einladungscode ungültig'; end if;
  select display_name into v_name from public.profiles where id = auth.uid();
  insert into public.group_members (group_id, user_id, display_name)
  values (g.id, auth.uid(), v_name)
  on conflict (group_id, user_id) do nothing;
  return g;
end;
$$;

-- Gast-Mitglied mit dem eigenen Konto verknüpfen (z. B. nachdem ein Gast die App installiert).
-- Der eigene bisherige Eintrag in der Gruppe wird in den Gast zusammengeführt.
create or replace function public.claim_guest_member(p_member_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m public.group_members;
  mine public.group_members;
begin
  select * into m from public.group_members where id = p_member_id;
  if m.id is null or m.user_id is not null then raise exception 'Gast nicht gefunden'; end if;
  if not public.is_group_member(m.group_id) then raise exception 'Kein Mitglied der Gruppe'; end if;
  select * into mine from public.group_members where group_id = m.group_id and user_id = auth.uid();

  if exists (select 1 from public.session_players a
             join public.session_players b on a.session_id = b.session_id
             where a.member_id = mine.id and b.member_id = p_member_id) then
    raise exception 'Du und der Gast wart am selben Abend dabei, Zusammenführen nicht möglich';
  end if;

  update public.session_players set member_id = p_member_id where member_id = mine.id;
  update public.settlements set from_member_id = p_member_id where from_member_id = mine.id;
  update public.settlements set to_member_id = p_member_id where to_member_id = mine.id;
  delete from public.group_members where id = mine.id;
  update public.group_members set user_id = auth.uid(), role = mine.role where id = p_member_id;
end;
$$;

-- Abend abschließen: Endstände speichern und Überweisungen (vom Client berechnet) ablegen.
-- p_cash_outs:  [{"session_player_id": uuid, "cash_out_cents": int}, ...]
-- p_transfers:  [{"from_member_id": uuid, "to_member_id": uuid, "amount_cents": int}, ...]
create or replace function public.finish_session(p_session_id uuid, p_cash_outs jsonb, p_transfers jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s public.game_sessions;
  v_total_in bigint;
  v_total_out bigint;
  v_missing int;
  c jsonb;
  t jsonb;
begin
  select * into s from public.game_sessions where id = p_session_id for update;
  if s.id is null then raise exception 'Abend nicht gefunden'; end if;
  if not public.is_group_member(s.group_id) then raise exception 'Kein Mitglied der Gruppe'; end if;
  if s.status <> 'running' then raise exception 'Abend ist bereits abgeschlossen'; end if;

  for c in select * from jsonb_array_elements(p_cash_outs) loop
    update public.session_players
       set cash_out_cents = (c ->> 'cash_out_cents')::bigint
     where id = (c ->> 'session_player_id')::uuid and session_id = p_session_id;
  end loop;

  select count(*) into v_missing from public.session_players
   where session_id = p_session_id and cash_out_cents is null;
  if v_missing > 0 then raise exception 'Es fehlen Endstände für % Spieler', v_missing; end if;

  select coalesce(sum(b.amount_cents), 0) into v_total_in
    from public.session_buy_ins b join public.session_players sp on sp.id = b.session_player_id
   where sp.session_id = p_session_id;
  select coalesce(sum(cash_out_cents), 0) into v_total_out
    from public.session_players where session_id = p_session_id;
  if v_total_in <> v_total_out then
    raise exception 'Summe der Endstände (%) passt nicht zu den Buy-ins (%)', v_total_out, v_total_in;
  end if;

  for t in select * from jsonb_array_elements(p_transfers) loop
    insert into public.settlements (group_id, session_id, from_member_id, to_member_id, amount_cents)
    select s.group_id, p_session_id, (t ->> 'from_member_id')::uuid, (t ->> 'to_member_id')::uuid,
           (t ->> 'amount_cents')::bigint
    where exists (select 1 from public.session_players where session_id = p_session_id and member_id = (t ->> 'from_member_id')::uuid)
      and exists (select 1 from public.session_players where session_id = p_session_id and member_id = (t ->> 'to_member_id')::uuid);
    if not found then raise exception 'Überweisung betrifft Spieler außerhalb des Abends'; end if;
  end loop;

  -- Überweisungen müssen genau die Gewinne/Verluste jedes Spielers ausgleichen.
  if exists (
    select 1
    from public.session_players sp
    left join lateral (
      select coalesce(sum(b.amount_cents), 0) as buy_in from public.session_buy_ins b
      where b.session_player_id = sp.id
    ) bi on true
    left join lateral (
      select
        coalesce(sum(st.amount_cents) filter (where st.to_member_id = sp.member_id), 0)
        - coalesce(sum(st.amount_cents) filter (where st.from_member_id = sp.member_id), 0) as received
      from public.settlements st where st.session_id = p_session_id
    ) tr on true
    where sp.session_id = p_session_id
      and sp.cash_out_cents - bi.buy_in <> tr.received
  ) then
    raise exception 'Überweisungen gleichen die Ergebnisse nicht aus';
  end if;

  update public.game_sessions set status = 'finished', finished_at = now() where id = p_session_id;
end;
$$;

-- Nur angemeldete Nutzer dürfen die RPCs aufrufen.
revoke execute on function public.create_group(text, text) from public, anon;
revoke execute on function public.join_group_by_code(text) from public, anon;
revoke execute on function public.claim_guest_member(uuid) from public, anon;
revoke execute on function public.finish_session(uuid, jsonb, jsonb) from public, anon;
grant execute on function public.create_group(text, text) to authenticated;
grant execute on function public.join_group_by_code(text) to authenticated;
grant execute on function public.claim_guest_member(uuid) to authenticated;
grant execute on function public.finish_session(uuid, jsonb, jsonb) to authenticated;
