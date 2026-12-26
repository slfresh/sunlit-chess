import { INVITE_PICTURE } from "./picture";

const STYLE = `
  :root { color-scheme: light dark; }
  body { font: 1.125rem/1.5 system-ui, sans-serif; max-width: 26rem; margin: 12vh auto; padding: 0 1.5rem; }
  h1 { font-size: 1.6rem; line-height: 1.25; }
  h2 { font-size: 1.25rem; line-height: 1.3; margin: 2rem 0 .5rem; }
  li { margin: .4rem 0; }
  .code { font: 600 2.25rem/1 ui-monospace, monospace; letter-spacing: .12em; margin: 1.5rem 0; user-select: all; }
  label { display: block; margin: 1.5rem 0 .5rem; }
  input { font: 1.2rem ui-monospace, monospace; width: 100%; box-sizing: border-box; padding: .6rem; }
  button { font: inherit; margin-top: 1rem; padding: .7rem 1.4rem; }
`;

const HEADERS = {
  "content-type": "text/html; charset=utf-8",
  "content-security-policy":
    "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'",
  "referrer-policy": "no-referrer",
  "x-content-type-options": "nosniff",
  "x-robots-tag": "noindex",
  "cache-control": "no-store",
};

const page = (title: string, body: string, status = 200, { head = "", style = "", top = "" } = {}) =>
  new Response(
    `<!doctype html><html lang="en"><meta charset="utf-8">` +
      `<meta name="viewport" content="width=device-width, initial-scale=1"><title>${title} - Sunlit Chess</title>` +
      `${head}<style>${STYLE}${style}</style><body>${top}<h1>${title}</h1>${body}</body></html>`,
    { status, headers: HEADERS },
  );

const INVITE_STYLE = `
  :root { color-scheme: dark; }
  body { margin: 0 auto; padding: 0 0 3rem; max-width: 34rem; background: #2a1a10; color: #fdf3df; }
  .picture { display: block; width: 100%; height: auto; }
  h1, p, details { margin-left: 1.5rem; margin-right: 1.5rem; }
  h1 { margin-top: 1.75rem; font-size: 1.75rem; }
  .button { display: block; margin: 1.5rem 1.5rem .75rem; padding: 1rem; border-radius: 1.1rem; text-align: center;
    font-weight: 700; font-size: 1.2rem; text-decoration: none; background: #ffc65c; color: #2a1a10; }
  .button.quiet { margin-top: .75rem; background: #3d281a; color: #fdf3df; }
  .button:focus-visible { outline: 3px solid #fdf3df; outline-offset: 3px; }
  details { margin-top: 2rem; }
  summary { cursor: pointer; padding: .6rem 0; }
  details p { margin-left: 0; margin-right: 0; }
  .code { margin: 1rem 0; }
`;

interface Visitor {
  /** The id of the Android app, if this server knows it. */
  app?: string | undefined;
  /** Everybody can get it from Google Play. */
  inStore: boolean;
  android: boolean;
}

/** What somebody can do on this page, by the kind of device. */
function inviteButtons(code: string, host: string, { app, inStore, android }: Visitor): string {
  if (!app) return "";
  const store = `https://play.google.com/store/apps/details?id=${encodeURIComponent(app)}`;
  const get = inStore
    ? `<a class="button quiet" href="${escaped(store)}">Get the app on Google Play</a>
       <p>New here? Install the app first, then tap your friend's link again.</p>`
    : "<p>You need the app Sunlit Chess. It is still being tested, so ask your friend how to get it.</p>";
  if (!android) return `<p><b>Sunlit Chess is for Android phones.</b> Open this link on an Android phone to play.</p>`;
  // Android opens the app with this address even when it does not know yet that the link belongs to the app.
  const fallback = inStore ? `S.browser_fallback_url=${encodeURIComponent(store)};` : "";
  const open = `intent://${host}/i/${code}#Intent;scheme=https;package=${app};${fallback}end`;
  return `<a class="button" href="${escaped(open)}">Open the game</a>${get}`;
}

/**
 * A phone with the app opens it instead of this page. Everybody else, and a phone that does not know the link yet, lands here.
 * `code` has been read as an invite code, so it is only letters and digits. `link` is the address of this page.
 */
export function invitePage(code: string, link: URL, visitor: Visitor): Response {
  const buttons = inviteButtons(code, link.host, visitor);
  const { width, height } = INVITE_PICTURE;
  const title = "Your friend wants to play chess with you";
  const about = "Tap to play in Sunlit Chess on Android. Free, no sign-up, no ads.";
  const picture = `${link.origin}/invite.jpg`;
  const head =
    `<meta name="description" content="${about}"><meta name="theme-color" content="#2a1a10">` +
    `<meta property="og:type" content="website"><meta property="og:site_name" content="Sunlit Chess">` +
    `<meta property="og:title" content="${title}"><meta property="og:description" content="${about}">` +
    `<meta property="og:url" content="${escaped(link.origin)}/i/${code}"><meta property="og:image" content="${escaped(picture)}">` +
    `<meta property="og:image:type" content="image/jpeg"><meta property="og:image:width" content="${width}">` +
    `<meta property="og:image:height" content="${height}"><meta property="og:image:alt" content="A chess board in the sun">` +
    `<meta name="twitter:card" content="summary_large_image">`;
  return page(
    title,
    `${buttons}
     <details${visitor.app ? "" : " open"}><summary>The app does not open?</summary>
       <p>Open Sunlit Chess, choose Play a friend, then I have a code, and type:</p>
       <p class="code">${code}</p>
     </details>
     <p>The invite works for one friend, for 24 hours.</p>`,
    200,
    { head, style: INVITE_STYLE, top: `<img class="picture" src="/invite.jpg" width="${width}" height="${height}" alt="">` },
  );
}

/** Shown by messengers beside the link, and on the page itself. */
export const invitePicture = () =>
  new Response(Uint8Array.from(atob(INVITE_PICTURE.base64), (sign) => sign.charCodeAt(0)), {
    headers: { "content-type": "image/jpeg", "x-content-type-options": "nosniff", "cache-control": "public, max-age=86400" },
  });

/** Tells Android that invite links belong to the app, so that they open it without asking. */
export const appLinks = (app: string, certs: string) =>
  Response.json(
    [
      {
        relation: ["delegate_permission/common.handle_all_urls"],
        target: { namespace: "android_app", package_name: app, sha256_cert_fingerprints: certs.split(",") },
      },
    ],
    { headers: { "cache-control": "public, max-age=3600" } },
  );

export const noInvitePage = () =>
  page("This invite link is not complete", "<p>Ask your friend to send the link or the code again.</p>", 404);

export const deletePage = () =>
  page(
    "Delete my online data",
    `<p>This removes your online player in Sunlit Chess and takes you out of every online game. A game you are playing now is lost.
     It cannot be undone.</p>
     <form method="post" action="/delete">
       <label for="code">Your deletion code</label>
       <input id="code" name="code" required maxlength="24" autocomplete="off" autocapitalize="characters"
         placeholder="XXXX-XXXX-XXXX-XXXX">
       <button>Delete my data</button>
     </form>
     <p>You find the code in the app under Play a friend, Change, Your data. Without the code, use the button there.</p>
     <p>Your friends still see the moves of finished games, without your name and picture, for at most 30 days.
     Safety copies of the server are gone after at most 14 days.</p>`,
  );

export const deletedPage = () => page("Your online data is deleted", "<p>Thank you for playing.</p>");

export const deleteFailedPage = (error: string, status: number) =>
  error === "not_found" || error === "bad_request"
    ? page(
        "We could not find that code",
        `<p>Please check it for typing mistakes. If you have used it before, your data is already gone.</p>
         <p><a href="/delete">Try again</a></p>`,
        status,
      )
    : page("That did not work", `<p>Please wait a minute and <a href="/delete">try again</a>.</p>`, status);

const escaped = (text: string) => text.replace(/[&<>"']/g, (sign) => `&#${sign.charCodeAt(0)};`);

/** What the server and the app really do. Change it together with them, and with docs/store/DATA_SAFETY.md. */
export const privacyPage = (owner: string, contact: string) =>
  page(
    "Privacy policy",
    `<p>For the app Sunlit Chess and its game server. Valid from 26 December 2026.</p>
     <p>In short: no sign-up, no advertising, no tracking. Only games with friends use the internet.</p>

     <h2>Who is responsible</h2>
     <p>${escaped(owner)}<br><a href="mailto:${escaped(contact)}">${escaped(contact)}</a></p>

     <h2>What stays on your phone</h2>
     <p>Games against the computer, puzzles, lessons, reviews and settings are kept only on your phone. We never see them. They stay
     until you delete them or remove the app. If your phone makes backups, they contain your games, reviews and your
     progress in puzzles and lessons. The maker of your phone's system handles those backups, not we.</p>

     <h2>What our server keeps when you play a friend</h2>
     <ul>
       <li><b>Your player:</b> a name and a picture that you pick from a list, a random player number, a check value for the
       key on your phone, a list of your current games, and the last day you used friend games.</li>
       <li><b>Your friend games:</b> both players, the time setting, the moves with the clocks, offers of a draw or a
       rematch, the result, when the game was made and ended, and when somebody was not connected.</li>
       <li><b>Your internet address (IP):</b> only briefly in the server's memory, to stop floods of requests. It is not
       written down.</li>
     </ul>
     <p>We do not ask for your real name, e-mail address, phone number, contacts or location. There is no chat.</p>

     <h2>Why, and on what legal ground</h2>
     <p>We need your player and your games to let you play with a friend, which is what you asked for (GDPR Article 6(1)(b)).
     Counting addresses and keeping safety copies protects the server; that is our legitimate interest (Article 6(1)(f)).
     Without this data, games with friends do not work. Everything else in the app does. No decisions about you are made
     automatically.</p>

     <h2>How long</h2>
     <ul>
       <li>An invite nobody used: 24 hours.</li>
       <li>A finished game: 30 days.</li>
       <li>Your player: until you delete it, or 12 months after you last used friend games.</li>
       <li>Safety copies of the server: at most 14 days more.</li>
     </ul>

     <h2>Who sees it</h2>
     <p>Your friend, wherever they are, sees the name and picture you picked, your moves and clock, and whether you are
     connected. Your friend's phone keeps the finished game with the name you picked. An invite goes out through the app you
     choose for sending it.</p>
     <p>The server stands in Germany and is rented from Hetzner Online GmbH, which runs the machine for us. We sell nothing and
     give your data to nobody else. The connection between the app and the server is encrypted. These web pages set no
     cookies and load nothing from anybody else.</p>
     <p>If you got the app from Google Play, Google shows us general numbers, reviews and crash reports from the store. The app
     itself sends no such reports.</p>

     <h2>Delete your data</h2>
     <p>In the app: Play a friend, Change, Delete my online data. Without the app: <a href="/delete">on this page</a>, with your
     deletion code. Your player is erased at once, and a game that is still running is lost. On the server, your friends still
     see the moves of finished games without your name and picture until the 30 days are over. Copies on their phones stay.</p>

     <h2>Your rights</h2>
     <p>You can ask us what we keep about you, get a copy, also to take elsewhere, have it corrected or deleted, have
     its use limited, or object to it. Write to the address above. We use your message only to answer you. Please add your deletion code only when you want us to delete your player: it is the one
     way to know which player is yours. You can also complain to the data protection authority of your country.</p>

     <h2>Children</h2>
     <p>Sunlit Chess is made for people aged 13 and older. It never asks for a real name or an age.</p>

     <h2>Changes</h2>
     <p>If this policy changes, the new text and its date appear on this page.</p>`,
  );

/** Where the complete source of every released version is. The GPL asks for this. */
export const sourcePage = (address: string) =>
  page(
    "Source code of Sunlit Chess",
    `<p>Sunlit Chess is free software under the GNU General Public License, version 3. You may use, study, share and change it.
     The complete source of every released version is here:</p>
     <p><a href="${escaped(address)}">${escaped(address)}</a></p>`,
  );
