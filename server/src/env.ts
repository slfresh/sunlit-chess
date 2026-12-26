import type { GameDO } from "./game";
import type { PlayerDO } from "./player";

export interface Env {
  GAMES: DurableObjectNamespace<GameDO>;
  PLAYERS: DurableObjectNamespace<PlayerDO>;
  LIMIT_GUESTS: RateLimit;
  LIMIT_GAMES: RateLimit;
  LIMIT_DELETION: RateLimit;
  /** Who runs this server and how to reach them. Without both there is no privacy policy page. */
  OWNER?: string;
  CONTACT?: string;
  /** The web address of the source code. */
  SOURCE?: string;
  /** The Android app that opens invite links: its id, and the SHA-256 fingerprints of the keys that sign it, with commas. */
  APP?: string;
  APP_CERTS?: string;
  /** "yes" once everybody can get the app from Google Play. */
  APP_IN_STORE?: string;
}
