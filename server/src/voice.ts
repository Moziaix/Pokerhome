import { AccessToken, TrackSource } from "livekit-server-sdk";

/**
 * Sprachchat über LiveKit (WebRTC). Ein Tisch = ein LiveKit-Raum "table:<roomId>".
 * Der Spielserver stellt die Tokens aus, weil er schon weiß, wer am Tisch sein darf.
 * Schlüssel bleiben auf dem Server; die App bekommt nur ein kurzlebiges Token.
 */
export interface VoiceConfig {
  url: string;
  apiKey: string;
  apiSecret: string;
  /** Gültigkeit des Tokens, z. B. "2h" */
  ttl: string;
}

export function voiceConfigFromEnv(env = process.env): VoiceConfig | null {
  const url = env.LIVEKIT_URL;
  const apiKey = env.LIVEKIT_API_KEY;
  const apiSecret = env.LIVEKIT_API_SECRET;
  if (!url || !apiKey || !apiSecret) return null;
  return { url, apiKey, apiSecret, ttl: env.LIVEKIT_TOKEN_TTL ?? "2h" };
}

export async function createVoiceToken(
  cfg: VoiceConfig,
  who: { identity: string; name: string; room: string },
): Promise<string> {
  const at = new AccessToken(cfg.apiKey, cfg.apiSecret, { identity: who.identity, name: who.name, ttl: cfg.ttl });
  at.addGrant({
    roomJoin: true,
    room: who.room,
    canPublish: true,
    canSubscribe: true,
    // nur Audio: keine Datenkanäle, Kamera/Bildschirm sperrt die App-Seite
    canPublishData: false,
    canPublishSources: [TrackSource.MICROPHONE],
  });
  return at.toJwt();
}
