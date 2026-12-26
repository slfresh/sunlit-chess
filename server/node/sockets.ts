type Listener = (event: any) => void;

/** What the host does when something happens on the server's end of a connection. */
export interface Owner {
  message(end: SocketEnd, data: string | ArrayBuffer): void;
  closed(end: SocketEnd): void;
  /** Runs `deliver` once everything written so far is safely stored, in the order of the calls. */
  afterSaving(deliver: () => void): void;
}

const OPEN = 1;
const CLOSING = 2;
const CLOSED = 3;

/**
 * One end of a live connection, with the part of Cloudflare's WebSocket that src/ uses. The server's end belongs to an
 * object; the other end is joined to the real network connection, or read directly by the tests.
 */
export class SocketEnd {
  readyState = OPEN;
  tags: string[] = [];
  /** When the last ping was answered without waking the object. */
  pingedAt: Date | null = null;

  private peer!: SocketEnd;
  private owner: Owner | null = null;
  private attachment: unknown = null;
  private readonly listeners: Record<string, Listener[]> = { message: [], close: [] };
  /** What arrived before anybody listened. */
  private early: (() => void)[] | null = [];

  static pair(): [SocketEnd, SocketEnd] {
    const [a, b] = [new SocketEnd(), new SocketEnd()];
    [a.peer, b.peer] = [b, a];
    return [a, b];
  }

  // The server's end.

  own(owner: Owner, tags: string[]): void {
    this.owner = owner;
    this.tags = tags;
  }

  serializeAttachment(value: unknown): void {
    this.attachment = structuredClone(value);
  }

  deserializeAttachment(): unknown {
    return structuredClone(this.attachment);
  }

  // The other end.

  accept(): void {
    const early = this.early ?? [];
    this.early = null;
    queueMicrotask(() => early.forEach((deliver) => deliver()));
  }

  addEventListener(type: "message" | "close", listener: Listener): void {
    this.listeners[type]!.push(listener);
  }

  // Both ends.

  send(data: string | ArrayBuffer): void {
    if (this.readyState !== OPEN) return;
    const { peer } = this;
    if (this.owner) this.owner.afterSaving(() => peer.receive("message", { data }));
    else if (peer.readyState === OPEN) peer.owner?.message(peer, data);
  }

  close(code = 1005, reason = ""): void {
    if (this.readyState !== OPEN) return;
    this.readyState = CLOSING;
    const { peer, owner } = this;
    if (!owner) return this.cut();
    owner.afterSaving(() => {
      peer.readyState = CLOSED;
      peer.receive("close", { code, reason });
      this.end();
    });
  }

  /** The connection is gone, without a goodbye. */
  cut(): void {
    this.readyState = CLOSED;
    this.peer.end();
  }

  /** The same from the server's end, whose object is not told. */
  cutFromHere(): void {
    if (this.readyState === CLOSED) return;
    this.readyState = CLOSED;
    this.peer.readyState = CLOSED;
    this.peer.receive("close", { code: 1006, reason: "" });
  }

  private end(): void {
    if (this.readyState === CLOSED) return;
    this.readyState = CLOSED;
    this.owner?.closed(this);
  }

  private receive(type: "message" | "close", event: object): void {
    const deliver = () => this.listeners[type]!.forEach((listener) => listener(event));
    if (this.early) this.early.push(deliver);
    else deliver();
  }
}
