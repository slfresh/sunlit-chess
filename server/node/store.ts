import { DatabaseSync } from "node:sqlite";
import type { StatementSync } from "node:sqlite";

const SCHEMA = `
  CREATE TABLE IF NOT EXISTS records (
    space TEXT NOT NULL, name TEXT NOT NULL, key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (space, name, key)
  );
  CREATE TABLE IF NOT EXISTS alarms (
    space TEXT NOT NULL, name TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (space, name)
  ) WITHOUT ROWID;
  CREATE INDEX IF NOT EXISTS alarms_at ON alarms (at);
  CREATE TABLE IF NOT EXISTS facts (key TEXT PRIMARY KEY, value INTEGER NOT NULL) WITHOUT ROWID;
`;
const VERSION = 1;

export interface Alarm {
  space: string;
  name: string;
  at: number;
}

/**
 * The one database file. Everything written in one go is stored in one step, and only then does anybody hear of it:
 * after a power cut the players know nothing that the server has forgotten.
 */
export class Store {
  private readonly db: DatabaseSync;
  private readonly statements = new Map<string, StatementSync>();
  private readonly waiting: (() => void)[] = [];
  private writing = false;
  private scheduled = false;
  private closed = false;

  /** @param onBroken the disk refused a write. Memory and disk differ from here on, so the process has to end. */
  constructor(
    file: string,
    private readonly onBroken: (error: unknown) => void,
  ) {
    this.db = new DatabaseSync(file, { timeout: 5000 });
    // secure_delete: what a player deletes is overwritten, not only marked as free.
    this.db.exec("PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL; PRAGMA secure_delete = ON;");
    const { user_version: version } = this.db.prepare("PRAGMA user_version").get() as { user_version: number };
    if (version > VERSION) throw new Error(`This database was made by a newer server (${version})`);
    this.db.exec(`${SCHEMA} PRAGMA user_version = ${VERSION};`);
  }

  get(space: string, name: string, key: string): string | undefined {
    return this.one("SELECT value FROM records WHERE space = ? AND name = ? AND key = ?", space, name, key)?.value;
  }

  list(space: string, name: string): { key: string; value: string }[] {
    return this.all("SELECT key, value FROM records WHERE space = ? AND name = ? ORDER BY key", space, name);
  }

  names(space: string): string[] {
    return this.all("SELECT DISTINCT name FROM records WHERE space = ?", space).map(({ name }) => name);
  }

  /** The names of all objects in `space` whose record `key` has this value in the field `path`. */
  find(space: string, key: string, path: string, value: string): string[] {
    const sql = "SELECT name FROM records WHERE space = ? AND key = ? AND json_extract(value, ?) = ?";
    return this.all(sql, space, key, path, value).map(({ name }) => name);
  }

  put(space: string, name: string, key: string, value: string): void {
    this.write("INSERT OR REPLACE INTO records (space, name, key, value) VALUES (?, ?, ?, ?)", space, name, key, value);
  }

  deleteAll(space: string, name: string): void {
    this.write("DELETE FROM records WHERE space = ? AND name = ?", space, name);
  }

  setAlarm(space: string, name: string, at: number): void {
    this.write("INSERT OR REPLACE INTO alarms (space, name, at) VALUES (?, ?, ?)", space, name, Math.ceil(at));
  }

  deleteAlarm(space: string, name: string): void {
    this.write("DELETE FROM alarms WHERE space = ? AND name = ?", space, name);
  }

  alarm(space: string, name: string): number | null {
    return this.one("SELECT at FROM alarms WHERE space = ? AND name = ?", space, name)?.at ?? null;
  }

  dueAlarms(now: number, most: number): Alarm[] {
    return this.all("SELECT space, name, at FROM alarms WHERE at <= ? ORDER BY at LIMIT ?", now, most);
  }

  nextAlarm(): number | null {
    return this.one("SELECT min(at) AS at FROM alarms")?.at ?? null;
  }

  fact(key: string): number | null {
    return this.one("SELECT value FROM facts WHERE key = ?", key)?.value ?? null;
  }

  setFact(key: string, value: number): void {
    this.write("INSERT OR REPLACE INTO facts (key, value) VALUES (?, ?)", key, value);
  }

  /** Runs `tell` once everything written so far is on the disk, in the order of the calls. */
  afterSaving(tell: () => void): void {
    this.waiting.push(tell);
    this.schedule();
  }

  /** Resolves once everything written so far is on the disk. */
  saved(): Promise<void> {
    return new Promise((resolve) => this.afterSaving(resolve));
  }

  /** Moves everything from the side file into the main file, so that nothing deleted stays readable there. */
  tidy(): void {
    this.save();
    this.db.exec("PRAGMA wal_checkpoint(TRUNCATE)");
  }

  close(): void {
    if (this.closed) return;
    this.save();
    this.closed = true;
    this.db.close();
  }

  private write(sql: string, ...values: (string | number)[]): void {
    if (this.closed) return;
    try {
      if (!this.writing) this.db.exec("BEGIN IMMEDIATE");
      this.writing = true;
      this.prepare(sql).run(...values);
    } catch (error) {
      this.broken(error);
      throw error;
    }
    this.schedule();
  }

  private schedule(): void {
    if (this.scheduled) return;
    this.scheduled = true;
    // After everything that has arrived by now: many games share one step, because waiting for the disk is what takes time.
    setImmediate(() => {
      this.scheduled = false;
      if (!this.closed) this.save();
    });
  }

  private save(): void {
    if (this.writing) {
      try {
        this.db.exec("COMMIT");
        this.writing = false;
      } catch (error) {
        return this.broken(error);
      }
    }
    for (const tell of this.waiting.splice(0)) {
      try {
        tell();
      } catch (error) {
        console.error("could not be told", error);
      }
    }
  }

  private broken(error: unknown): void {
    this.closed = true;
    this.waiting.length = 0;
    this.onBroken(error);
  }

  private prepare(sql: string): StatementSync {
    let statement = this.statements.get(sql);
    if (!statement) this.statements.set(sql, (statement = this.db.prepare(sql)));
    return statement;
  }

  private one = (sql: string, ...values: (string | number)[]) => this.prepare(sql).get(...values) as any;
  private all = (sql: string, ...values: (string | number)[]) => this.prepare(sql).all(...values) as any[];
}

/** Copies the database into a new file while the server goes on. */
export function backUp(file: string, to: string): void {
  const db = new DatabaseSync(file, { readOnly: true, timeout: 5000 });
  try {
    db.prepare("VACUUM INTO ?").run(to);
  } finally {
    db.close();
  }
}
