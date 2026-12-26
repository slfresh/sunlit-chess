/** What Cloudflare's runtime has and Node does not. Imported before anything from src/. */
import { timingSafeEqual } from "node:crypto";
import { SocketEnd } from "./sockets";

/** Node refuses to make a response with status 101, which stands for "this is a live connection now". */
class LiveResponse extends Response {
  declare readonly webSocket: any;

  constructor(body?: any, init?: any) {
    super(body, init?.status === 101 ? { ...init, status: 200 } : init);
    const live = init?.status === 101;
    if (live) Object.defineProperty(this, "status", { value: 101 });
    Object.defineProperty(this, "webSocket", { value: live ? init.webSocket : null });
  }
}

class WebSocketPair {
  readonly 0: SocketEnd;
  readonly 1: SocketEnd;

  constructor() {
    [this[0], this[1]] = SocketEnd.pair();
  }
}

class WebSocketRequestResponsePair {
  constructor(
    readonly request: string,
    readonly response: string,
  ) {}
}

Object.assign(globalThis, { Response: LiveResponse, WebSocketPair, WebSocketRequestResponsePair });
Object.assign(crypto.subtle, { timingSafeEqual });
