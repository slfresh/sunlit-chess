import type { SocketEnd } from "./sockets";
import { Store } from "./store";

const SECOND = 1000;
const MINUTE = 60 * SECOND;
/** An object nobody has asked for anything for this long leaves the memory. */
const IDLE_AFTER = MINUTE;
const LONGEST_TIMER = MINUTE;
const ALARMS_AT_ONCE = 100;
const BETWEEN_ALARMS = 200;

type ObjectClass = new (ctx: any, env: any) => any;

interface Entry {
  space: string;
  name: string;
  ctx: Context;
  object: any;
  running: number;
  usedAt: number;
  ringing: boolean;
  /** How often its alarm has failed in a row. */
  failures: number;
}

export interface HostOptions {
  file: string;
  objects: Record<string, ObjectClass>;
  /** Added to what the objects and the worker get as `env`. */
  env?: Record<string, unknown>;
  onBroken: (error: unknown) => void;
  /** False in tests that ring the alarms themselves. */
  rings?: boolean;
}

/**
 * Does in one Node process what Cloudflare does for Durable Objects: exactly one object per name, with its records, one
 * alarm and its live connections. Only what src/ uses is here.
 */
export class Host {
  readonly env: Record<string, any>;
  readonly store: Store;
  private readonly entries = new Map<string, Entry>();
  private readonly rings: boolean;
  private timer: NodeJS.Timeout | null = null;
  private timerAt = Infinity;
  private readonly sweeper: NodeJS.Timeout;
  private stopped = false;

  constructor(private readonly options: HostOptions) {
    this.store = new Store(options.file, options.onBroken);
    this.rings = options.rings ?? true;
    this.env = { ...options.env };
    for (const space of Object.keys(options.objects)) {
      this.env[space] = { getByName: (name: string) => this.stub(space, name) };
    }
    this.sweeper = setInterval(() => this.sweep(), MINUTE).unref();
  }

  /** Starts ringing alarms, also those whose time came while the server was away. */
  start(): void {
    this.expectAlarm(this.store.nextAlarm() ?? Infinity);
  }

  /** Stops at once. The objects are not told: as far as they know, it is a power cut. */
  stop(): void {
    this.stopped = true;
    clearInterval(this.sweeper);
    if (this.timer) clearTimeout(this.timer);
    this.store.close();
  }

  // Calling objects.

  /** Calls arrive a little later and get copies, exactly as if the object were on another machine. */
  private stub(space: string, name: string): any {
    return new Proxy(
      {},
      {
        get: (_, method) => {
          // Not a promise, although it answers to every name.
          if (typeof method !== "string" || method === "then") return undefined;
          if (method === "fetch") {
            return (url: string, init: RequestInit) =>
              this.run(space, name, (object) => object.fetch(new Request(url, init)));
          }
          return async (...values: unknown[]) => {
            const copies = structuredClone(values);
            return structuredClone(await this.run(space, name, (object) => object[method](...copies)));
          };
        },
      },
    );
  }

  async run<T>(space: string, name: string, work: (object: any, ctx: Context) => T | Promise<T>): Promise<T> {
    await undefined;
    if (this.stopped) throw new Error("The server is stopping");
    const entry = this.entry(space, name);
    entry.running++;
    try {
      return await work(this.wake(entry), entry.ctx);
    } finally {
      entry.running--;
      entry.usedAt = performance.now();
    }
  }

  private entry(space: string, name: string): Entry {
    const key = `${space}/${name}`;
    let entry = this.entries.get(key);
    if (!entry) {
      entry = { space, name, ctx: null!, object: null, running: 0, usedAt: performance.now(), ringing: false, failures: 0 };
      entry.ctx = new Context(this, entry);
      this.entries.set(key, entry);
    }
    return entry;
  }

  private wake(entry: Entry): any {
    return (entry.object ??= new this.options.objects[entry.space]!(entry.ctx, this.env));
  }

  /** Forgets what the object has in memory. Its connections stay. */
  evict(space: string, name: string): void {
    this.entry(space, name).object = null;
  }

  /** Forgets the object and cuts its connections. */
  abort(space: string, name: string): void {
    const entry = this.entry(space, name);
    this.entries.delete(`${space}/${name}`);
    entry.ctx.cutAll();
  }

  private sweep(): void {
    const now = performance.now();
    for (const [key, entry] of this.entries) {
      const busy = entry.running > 0 || entry.ringing || entry.ctx.getWebSockets().length > 0;
      if (!busy && now - entry.usedAt > IDLE_AFTER) this.entries.delete(key);
    }
  }

  get objectsInMemory(): number {
    return this.entries.size;
  }

  // Connections.

  message(entry: Entry, end: SocketEnd, data: string | ArrayBuffer): void {
    this.tell(entry, "message", (object) => object.webSocketMessage?.(end, data));
  }

  closed(entry: Entry, end: SocketEnd): void {
    this.tell(entry, "close", (object) => object.webSocketClose?.(end));
  }

  private tell(entry: Entry, what: string, work: (object: any) => unknown): void {
    if (this.stopped) return;
    // An object that was thrown away hears nothing more.
    if (this.entries.get(`${entry.space}/${entry.name}`) !== entry) return;
    this.run(entry.space, entry.name, work).catch((error) => console.error(`${entry.space} ${what} failed`, error));
  }

  // Alarms.

  setAlarm(entry: Entry, at: number): void {
    entry.failures = 0;
    this.store.setAlarm(entry.space, entry.name, at);
    this.expectAlarm(at);
  }

  private expectAlarm(at: number): void {
    if (!this.rings || this.stopped || at >= this.timerAt) return;
    if (this.timer) clearTimeout(this.timer);
    this.timerAt = at;
    // Never sleeps long: the PC's clock may be set, and timers cannot be longer than 24 days.
    const wait = Math.min(LONGEST_TIMER, Math.max(0, at - Date.now()));
    this.timer = setTimeout(() => this.ringAll(), wait);
  }

  private ringAll(): void {
    this.timer = null;
    this.timerAt = Infinity;
    const due = this.store.dueAlarms(Date.now(), ALARMS_AT_ONCE);
    for (const { space, name } of due) void this.ring(space, name);
    // Those that are ringing now stay in the list until they are done; `ring` looks again after each.
    const next = this.store.nextAlarm();
    if (next !== null) this.expectAlarm(Math.max(next, Date.now() + (due.length ? BETWEEN_ALARMS : 0)));
  }

  /** Runs the object's alarm now. It stays noted until it has worked, so that a crash in between repeats it. */
  async ring(space: string, name: string): Promise<boolean> {
    const at = this.store.alarm(space, name);
    if (at === null || this.stopped) return false;
    const entry = this.entry(space, name);
    if (entry.ringing) return false;
    entry.ringing = true;
    let setAgain = false;
    entry.ctx.onAlarmChange = () => (setAgain = true);
    try {
      await this.run(space, name, (object) => object.alarm());
      if (!setAgain) this.store.deleteAlarm(space, name);
      entry.failures = 0;
    } catch (error) {
      if (this.stopped) return false;
      console.error(`${space} alarm failed`, error);
      const { failures } = entry;
      if (!setAgain) this.setAlarm(entry, Date.now() + Math.min(MINUTE * 10, 2 * SECOND * 2 ** failures));
      entry.failures = failures + 1;
    } finally {
      entry.ctx.onAlarmChange = null;
      entry.ringing = false;
    }
    return true;
  }
}

/** What an object gets as `this.ctx`. */
class Context {
  readonly id: { name: string };
  readonly storage: any;
  onAlarmChange: (() => void) | null = null;
  private readonly ends = new Set<SocketEnd>();
  private auto: { request: string; response: string } | null = null;

  constructor(
    private readonly host: Host,
    private readonly entry: Entry,
  ) {
    const { space, name } = entry;
    const { store } = host;
    this.id = { name };
    const read = (value: string | undefined) => (value === undefined ? undefined : JSON.parse(value));
    this.storage = {
      kv: {
        get: (key: string) => read(store.get(space, name, key)),
        put: (key: string, value: unknown) => {
          const text = JSON.stringify(value);
          if (store.get(space, name, key) !== text) store.put(space, name, key, text);
        },
        list: () => store.list(space, name).map(({ key, value }) => [key, read(value)]),
      },
      setAlarm: async (at: number) => {
        this.onAlarmChange?.();
        host.setAlarm(entry, at);
      },
      getAlarm: async () => store.alarm(space, name),
      deleteAlarm: async () => {
        this.onAlarmChange?.();
        store.deleteAlarm(space, name);
      },
      deleteAll: async () => store.deleteAll(space, name),
    };
  }

  acceptWebSocket(end: SocketEnd, tags: string[]): void {
    this.ends.add(end);
    end.own(
      {
        message: (_, data) => {
          if (data !== this.auto?.request) return this.host.message(this.entry, end, data);
          end.pingedAt = new Date();
          end.send(this.auto.response);
        },
        closed: () => {
          this.ends.delete(end);
          this.host.closed(this.entry, end);
        },
        afterSaving: (deliver) => this.host.store.afterSaving(deliver),
      },
      tags,
    );
  }

  getWebSockets = (tag?: string) => [...this.ends].filter((end) => tag === undefined || end.tags.includes(tag));
  getTags = (end: SocketEnd) => end.tags;
  setWebSocketAutoResponse = (pair: { request: string; response: string }) => void (this.auto = pair);
  getWebSocketAutoResponseTimestamp = (end: SocketEnd) => end.pingedAt;
  abort = () => this.host.abort(this.entry.space, this.entry.name);

  cutAll(): void {
    for (const end of this.ends) end.cutFromHere();
    this.ends.clear();
  }
}
