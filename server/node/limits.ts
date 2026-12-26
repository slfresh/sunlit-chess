import { BlockList, isIPv4 } from "node:net";

/** The same limits as in wrangler.jsonc, which a test compares. */
export const LIMITS = {
  LIMIT_GUESTS: { limit: 10, period: 60 },
  LIMIT_GAMES: { limit: 60, period: 60 },
  LIMIT_DELETION: { limit: 5, period: 60 },
};

/** Counts calls per key. Kept in memory only, so that no address is ever stored. */
export class Limiter {
  private readonly seen = new Map<string, { count: number; until: number }>();
  private cleanAt = 0;

  constructor(
    private readonly most: number,
    private readonly seconds: number,
    private readonly now: () => number = () => performance.now(),
  ) {}

  async limit({ key }: { key: string }): Promise<{ success: boolean }> {
    const now = this.now();
    if (now >= this.cleanAt) {
      this.cleanAt = now + this.seconds * 1000;
      for (const [old, { until }] of this.seen) if (until <= now) this.seen.delete(old);
    }
    let entry = this.seen.get(key);
    if (!entry || entry.until <= now) this.seen.set(key, (entry = { count: 0, until: now + this.seconds * 1000 }));
    entry.count++;
    return { success: entry.count <= this.most };
  }
}

/**
 * Whom to count: the last address the proxy on this machine has noted, never one the caller made up. All of a home's
 * IPv6 addresses count as one. `proxies` are more places where the proxy may be, such as Docker's inner networks.
 */
export function callerOf(
  direct: string | undefined,
  forwarded: string | string[] | undefined,
  proxies?: BlockList,
): string {
  const plain = direct?.replace(/^::ffff:(?=\d+\.)/i, "") ?? "";
  const local = plain === "127.0.0.1" || plain === "::1" || (isIPv4(plain) && !!proxies?.check(plain));
  const noted = [forwarded ?? []].flat().join(",").split(",").at(-1)!.trim();
  const address = ((local && noted) || direct || "unknown").toLowerCase().replace(/^::ffff:(?=\d+\.)/, "");
  if (!address.includes(":")) return address;
  const [head = "", tail] = address.split("::");
  const groups = head ? head.split(":") : [];
  if (tail !== undefined) {
    const last = tail ? tail.split(":") : [];
    while (groups.length + last.length < 8) groups.push("0");
    groups.push(...last);
  }
  return `${groups.slice(0, 4).map((group) => group.replace(/^0+(?=.)/, "")).join(":")}::/64`;
}

/** Reads a network such as 172.16.0.0/12. */
export function networkOf(text: string): BlockList {
  const [address = "", bits] = text.split("/");
  if (!isIPv4(address) || !/^([89]|[12]\d|3[0-2])$/.test(bits ?? "")) {
    throw new Error(`CHESS_PROXY has to look like 172.16.0.0/12, not ${text}`);
  }
  const list = new BlockList();
  list.addSubnet(address, Number(bits), "ipv4");
  return list;
}
