import { createClient, type SupabaseClient } from "@supabase/supabase-js";

export interface AuthUser {
  userId: string;
  name: string;
}

export interface AuthOptions {
  /** Nur Entwicklung: Gäste ohne Supabase-Konto zulassen. */
  allowGuests: boolean;
  supabase: SupabaseClient | null;
  /** Tabelle mit Gruppen-Mitgliedschaften aus Stufe 1 (Spalten group_id, user_id). */
  groupMembersTable: string;
}

export function authOptionsFromEnv(env = process.env): AuthOptions {
  const url = env.SUPABASE_URL;
  const key = env.SUPABASE_SERVICE_ROLE_KEY;
  return {
    allowGuests: env.ALLOW_GUESTS === "1" || env.ALLOW_GUESTS === "true",
    supabase: url && key ? createClient(url, key, { auth: { persistSession: false } }) : null,
    groupMembersTable: env.GROUP_MEMBERS_TABLE ?? "group_members",
  };
}

/**
 * Prüft das Supabase-Zugriffstoken der App und, falls der Tisch zu einer Gruppe gehört,
 * ob der Spieler Mitglied dieser Gruppe ist.
 */
export async function authenticate(
  opts: AuthOptions,
  token: string | undefined,
  joinOptions: { guestName?: string; guestId?: string } | undefined,
  groupId: string | undefined,
): Promise<AuthUser> {
  if (token && opts.supabase) {
    const { data, error } = await opts.supabase.auth.getUser(token);
    if (error || !data.user) throw new Error("Anmeldung ungültig");
    const user = data.user;
    if (groupId) {
      const { data: rows, error: gErr } = await opts.supabase
        .from(opts.groupMembersTable)
        .select("user_id")
        .eq("group_id", groupId)
        .eq("user_id", user.id)
        .limit(1);
      if (gErr) throw new Error("Gruppe konnte nicht geprüft werden");
      if (!rows?.length) throw new Error("Du bist nicht Mitglied dieser Gruppe");
    }
    // Anzeigename aus dem Stufe-1-Profil, sonst aus den Konto-Metadaten
    const { data: profile } = await opts.supabase.from("profiles").select("display_name").eq("id", user.id).maybeSingle();
    const meta = user.user_metadata ?? {};
    const name = String(profile?.display_name ?? meta.display_name ?? user.email?.split("@")[0] ?? "Spieler").slice(0, 24);
    return { userId: user.id, name };
  }
  if (opts.allowGuests) {
    const name = String(joinOptions?.guestName ?? "Gast").slice(0, 24) || "Gast";
    const userId = `guest:${joinOptions?.guestId ?? globalThis.crypto.randomUUID()}`;
    return { userId, name };
  }
  throw new Error("Anmeldung erforderlich");
}
