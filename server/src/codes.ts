/** No 0, 1, I, L or O, which are easy to mix up. */
export const CODE_ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
const INVITE_LENGTH = 8;
const DELETION_LENGTH = 16;

function randomCode(length: number): string {
  let code = "";
  while (code.length < length) {
    for (const byte of crypto.getRandomValues(new Uint8Array(length))) {
      // 248 is the largest multiple of 31 in a byte: anything above would make some letters likelier.
      if (byte < 248 && code.length < length) code += CODE_ALPHABET[byte % CODE_ALPHABET.length];
    }
  }
  return code;
}

function readCode(text: unknown, length: number): string | null {
  if (typeof text !== "string" || text.length > 64) return null;
  const code = text.toUpperCase().replace(/[\s-]/g, "");
  return code.length === length && [...code].every((c) => CODE_ALPHABET.includes(c)) ? code : null;
}

export const newInviteCode = () => randomCode(INVITE_LENGTH);
export const readInviteCode = (text: unknown) => readCode(text, INVITE_LENGTH);
export const newDeletionCode = () => randomCode(DELETION_LENGTH);
export const readDeletionCode = (text: unknown) => readCode(text, DELETION_LENGTH);
export const showDeletionCode = (code: string) => code.match(/.{4}/g)!.join("-");

export function newSecret(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=/g, "");
}

export async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** The code leads to the player; the id does not lead back to the code. */
export async function playerIdFor(deletionCode: string): Promise<string> {
  return (await sha256(`chess-player:${deletionCode}`)).slice(0, 32);
}

export function sameHash(a: string, b: string): boolean {
  const encode = (text: string) => new TextEncoder().encode(text);
  return a.length === b.length && crypto.subtle.timingSafeEqual(encode(a), encode(b));
}
