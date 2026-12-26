import { runDurableObjectAlarm } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { CODE_ALPHABET } from "../src/codes";
import { DAY, HOUR } from "../src/protocol";
import { Player, body, gameStub, http, pass, stopTime, stored } from "./helpers";

beforeEach(() => void stopTime());

const TIME = { initialMs: 300_000, incrementMs: 0 };
const problem = async (response: Promise<Response>) => [(await response).status, (await body(response)).error];

describe("guests", () => {
  it("get an id, a secret and a deletion code; only the hash of the secret is stored", async () => {
    const guest = await Player.create();
    expect(guest.playerId).toMatch(/^[0-9a-f]{32}$/);
    expect(guest.secret).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(guest.deletionCode).toMatch(new RegExp(`^([${CODE_ALPHABET}]{4}-){3}[${CODE_ALPHABET}]{4}$`));
    const text = await stored();
    expect(text).toContain(guest.playerId);
    expect(text).not.toContain(guest.secret);
    expect(text).not.toContain(guest.deletionCode);
    expect(text).not.toContain(guest.deletionCode.replaceAll("-", ""));
  });

  it.each([
    [{ name: "Free Text", avatar: "fox" }],
    [{ name: "Quiet Rook", avatar: "https://example.com/me.png" }],
    [{ name: ["Quiet Rook"], avatar: "fox" }],
    [{ name: "Quiet Rook" }],
    [null],
  ])("cannot be made from %j", async (json) => {
    const made = http("/v1/guests", { method: "POST", body: JSON.stringify(json) });
    expect(await problem(made)).toEqual([400, "bad_request"]);
  });

  it("need the right secret", async () => {
    const [guest, second] = [await Player.create(), await Player.create()];
    const create = (authorization: string) =>
      problem(
        http("/v1/games", {
          method: "POST",
          headers: { authorization },
          body: JSON.stringify({ id: "request-1", time: TIME, side: "white" }),
        }),
      );
    expect(await create("")).toEqual([401, "unauthorized"]);
    expect(await create(`Bearer ${guest.playerId}.${second.secret}`)).toEqual([401, "unauthorized"]);
    expect(await create(`Bearer ${"0".repeat(32)}.${guest.secret}`)).toEqual([401, "unauthorized"]);
  });

  it("can change name and avatar for their next games", async () => {
    const guest = await Player.create("Quiet Rook", "fox");
    expect((await guest.call("PUT", "/v1/me", { name: "Bold Rook", avatar: "koi" })).status).toBe(200);
    const code = await guest.invite();
    const preview = await body((await Player.create()).call("GET", `/v1/invites/${code}`));
    expect(preview.from).toEqual({ name: "Bold Rook", avatar: "koi" });
  });
});

describe("invites", () => {
  it("show who invites, and are joined with any spelling of the code", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    const made = await body(creator.call("POST", "/v1/games", { id: "request-1", time: TIME, side: "black" }));
    expect(made.gameId).toMatch(new RegExp(`^[${CODE_ALPHABET}]{8}$`));
    expect(made).toMatchObject({ link: `https://chess.test/i/${made.gameId}`, expiresAt: Date.now() + DAY });
    const preview = await body(friend.call("GET", `/v1/invites/${made.gameId}`));
    expect(preview).toEqual({
      from: { name: "Quiet Rook", avatar: "fox" },
      time: TIME,
      side: "white",
      expiresAt: made.expiresAt,
    });
    const spelled = `${made.gameId.slice(0, 4)}-${made.gameId.slice(4)}`.toLowerCase();
    expect(await body(friend.join(spelled))).toEqual({ gameId: made.gameId, side: "white" });
  });

  it("are single use, but the same friend may ask again", async () => {
    const [creator, friend, third] = [await Player.create(), await Player.create(), await Player.create()];
    const code = await creator.invite();
    expect(await problem(creator.join(code))).toEqual([409, "own_invite"]);
    const answers = await Promise.all([friend.join(code), third.join(code)]);
    expect(answers.map((a) => a.status).sort()).toEqual([200, 409]);
    const [winner, loser] = answers[0]!.status === 200 ? [friend, third] : [third, friend];
    expect((await winner.join(code)).status).toBe(200);
    expect(await problem(loser.join(code))).toEqual([409, "invite_used"]);
    expect(await problem(loser.call("GET", `/v1/invites/${code}`))).toEqual([409, "invite_used"]);
    await expect(loser.connect(code)).rejects.toThrow("404");
  });

  it("expire after 24 hours even if the alarm is late, and are then erased", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    const code = await creator.invite();
    pass(DAY - 1);
    expect((await friend.call("GET", `/v1/invites/${code}`)).status).toBe(200);
    pass(1);
    expect(await problem(friend.join(code))).toEqual([404, "not_found"]);
    expect(await stored()).toContain(code);
    await runDurableObjectAlarm(gameStub(code));
    expect(await stored()).not.toContain(code);
    expect(await problem(friend.join(code))).toEqual([404, "not_found"]);
  });

  it("give the same game when the request is repeated, and nothing after it was cancelled", async () => {
    const creator = await Player.create();
    const create = () => creator.call("POST", "/v1/games", { id: "request-1", time: TIME, side: "random" });
    const [first, second] = await Promise.all([body(create()), body(create())]);
    pass(HOUR);
    expect(second).toEqual(first);
    expect(await body(create())).toEqual(first);
    expect((await creator.call("DELETE", `/v1/games/${first.gameId}`)).status).toBe(200);
    expect(await problem(create())).toEqual([404, "not_found"]);
    expect(await problem((await Player.create()).join(first.gameId))).toEqual([404, "not_found"]);
  });

  it("can be cancelled by a player only, and only before the game starts", async () => {
    const [creator, friend, stranger] = [await Player.create(), await Player.create(), await Player.create()];
    const code = await creator.invite();
    expect(await problem(stranger.call("DELETE", `/v1/games/${code}`))).toEqual([404, "not_found"]);
    await friend.join(code);
    const waiting = await creator.connect(code);
    await friend.connect(code);
    await waiting.until((s) => s.status === "playing");
    expect(await problem(creator.call("DELETE", `/v1/games/${code}`))).toEqual([409, "already_started"]);

    await waiting.send("resign");
    await waiting.until((s) => s.status === "finished");
    expect(await problem(creator.call("DELETE", `/v1/games/${code}`))).toEqual([409, "game_over"]);

    const second = await creator.invite();
    await friend.join(second);
    const other = await creator.connect(second);
    const gently = `/v1/games/${second}?only=open`;
    expect(await problem(creator.call("DELETE", gently))).toEqual([409, "already_started"]);
    const third = await creator.invite();
    expect((await creator.call("DELETE", `/v1/games/${third}?only=open`)).status).toBe(200);
    expect((await friend.call("DELETE", `/v1/games/${second}`)).status).toBe(200);
    expect(await other.untilClosed()).toBe(4004);
  });

  it.each([
    [{ id: "request-1", time: { initialMs: 59_000, incrementMs: 0 }, side: "white" }],
    [{ id: "request-1", time: { initialMs: 60_500, incrementMs: 0 }, side: "white" }],
    [{ id: "request-1", time: { initialMs: 60_000, incrementMs: -1000 }, side: "white" }],
    [{ id: "request-1", time: { initialMs: 60_000, incrementMs: 61_000 }, side: "white" }],
    [{ id: "request-1", time: { initialMs: "60000", incrementMs: 0 }, side: "white" }],
    [{ id: "request-1", time: TIME, side: "green" }],
    [{ id: "x", time: TIME, side: "white" }],
    [{ time: TIME, side: "white" }],
  ])("cannot be made from %j", async (json) => {
    const creator = await Player.create();
    expect(await problem(creator.call("POST", "/v1/games", json))).toEqual([400, "bad_request"]);
  });

  it("a looked-up code that does not exist leaves nothing behind", async () => {
    const before = await stored();
    const guest = await Player.create();
    expect(await problem(guest.join("ZZZZZZZZ"))).toEqual([404, "not_found"]);
    expect(await problem(guest.join("O0O0O0O0"))).toEqual([404, "not_found"]);
    expect(await stored()).not.toContain("ZZZZZZZZ");
    expect(before).not.toContain(guest.playerId);
  });
});

describe("limits", () => {
  it("stop a flood of new guests from one address only", async () => {
    const make = (from: string) =>
      http("/v1/guests", { method: "POST", from, body: JSON.stringify({ name: "Quiet Rook", avatar: "fox" }) });
    const statuses: number[] = [];
    for (let i = 0; i < 12; i++) statuses.push((await make("192.0.2.1")).status);
    expect(statuses.filter((s) => s === 201)).toHaveLength(10);
    expect(statuses.at(-1)).toBe(429);
    expect((await make("192.0.2.2")).status).toBe(201);
  });

  it("stop guessing deletion codes", async () => {
    const body = '{"deletionCode":"AAAABBBBCCCCDDDD"}';
    const guess = () => http("/v1/delete", { method: "POST", from: "192.0.2.3", body });
    const statuses: number[] = [];
    for (let i = 0; i < 7; i++) statuses.push((await guess()).status);
    expect(statuses).toEqual([404, 404, 404, 404, 404, 429, 429]);
  });

  it("allow 30 new games an hour", async () => {
    const guest = await Player.create();
    for (let i = 0; i < 30; i++) await guest.invite();
    const more = () => guest.call("POST", "/v1/games", { id: crypto.randomUUID(), time: TIME, side: "white" });
    expect(await problem(more())).toEqual([429, "rate_limited"]);
    pass(HOUR);
    expect((await more()).status).toBe(201);
  });

  it("refuse large bodies, also without a length header", async () => {
    const large = `{"name":"${"x".repeat(1100)}"}`;
    expect(await problem(http("/v1/guests", { method: "POST", body: large }))).toEqual([413, "too_large"]);
    const stream = new Response(large).body!;
    expect(await problem(http("/v1/guests", { method: "POST", body: stream }))).toEqual([413, "too_large"]);
  });

  it("answer unknown paths and broken JSON plainly", async () => {
    expect((await http("/v1/players")).status).toBe(404);
    expect((await http("/v1/games/ABCDEFGH/socket/more")).status).toBe(404);
    expect((await http("/")).status).toBe(404);
    expect(await problem(http("/v1/guests", { method: "POST", body: "{" }))).toEqual([400, "bad_request"]);
  });
});

describe("the invite page", () => {
  it("shows the code and runs no script", async () => {
    const response = await http("/i/abcd-2345");
    const html = await response.text();
    expect(html).toContain(">ABCD2345<");
    expect(html).not.toMatch(/<script/i);
    expect(response.headers.get("content-security-policy")).toContain("default-src 'none'");
  });

  it("has a title and a picture for messengers", async () => {
    const html = await (await http("/i/ABCD2345")).text();
    expect(html).toContain('property="og:title" content="Your friend wants to play chess with you"');
    expect(html).toContain('property="og:image" content="https://chess.test/invite.jpg"');
    const picture = await http("/invite.jpg");
    expect(picture.headers.get("content-type")).toBe("image/jpeg");
    const bytes = new Uint8Array(await picture.arrayBuffer());
    expect([...bytes.slice(0, 3), ...bytes.slice(-2)]).toEqual([0xff, 0xd8, 0xff, 0xff, 0xd9]);
    expect(bytes.length).toBeLessThan(300_000); // WhatsApp shows no larger ones.
  });

  it("offers no app that the server does not know", async () => {
    expect(await (await http("/i/ABCD2345")).text()).not.toMatch(/intent:|play\.google/);
    expect((await http("/.well-known/assetlinks.json")).status).toBe(404);
  });

  it("does not repeat what is not a code", async () => {
    const response = await http("/i/%3Cscript%3Ealert(1)%3C%2Fscript%3E");
    expect(response.status).toBe(404);
    expect(await response.text()).not.toContain("alert");
  });
});
