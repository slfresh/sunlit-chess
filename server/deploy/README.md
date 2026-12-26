# Chess game server on your own machine

It lets two phones play each other. It needs Linux with systemd (Ubuntu 22.04 or newer, Debian 12 or newer; for `--caddy` Ubuntu 24.04 or newer), about
200 MB of memory and 500 MB of disk, and a web address (domain) that points to the machine.

It lives only in `/opt/chess` (programs), `/etc/chess` (settings) and `/var/lib/chess` (games, players, copies). It runs
as its own user with no rights, listens only inside the machine, and is reached through a web server with https.

## Before you begin

1. At your domain provider, add an **A record** for the address, such as `chess.example.com`, with the machine's IPv4
   address. If the machine has IPv6, add an **AAAA record** too.
2. Ports 80 and 443 have to be open in the firewall (at Hetzner: Cloud Console, Firewalls).

## Install or update

Copy `chess-server.tar.gz` to the machine, then:

```
tar -xzf chess-server.tar.gz
cd chess-server
sudo bash install.sh chess.example.com --caddy
```

Leave out `--caddy` if a web server already runs there. The installer changes nothing about it; add this instead:

- **Caddy:** the lines in `Caddyfile`, then `sudo systemctl reload caddy`
- **nginx:** the file `nginx.conf`, then `sudo certbot --nginx -d chess.example.com`

Another web server has to do the same: https outside, `http://127.0.0.1:8787` inside, live
connections (WebSocket) allowed, and the caller's address as the last entry of `X-Forwarded-For`.

**A web server in Docker** cannot reach `127.0.0.1` of the machine. Use `--docker` instead of `--caddy`, also for every
update. The game server then listens on Docker's inner address, which the internet cannot reach, and the firewall `ufw`
gets one rule that lets only containers in. Send the address there; with Caddy:

```
chess.example.com {
	reverse_proxy 172.17.0.1:8787
	handle_errors {
		respond "{http.error.status_code}" {http.error.status_code}
	}
}
```

Leave out the AAAA record in this case, unless your Docker network has IPv6: all IPv6 visitors would look like one, and
the limits against floods would stop them.

An update cuts the connections for about a second. The phones reconnect by themselves, and nobody loses time on the
clock. If the new version does not start, the installer goes back to the one before.

**Check:** `https://chess.example.com/health` answers `{"ok":true}`.

## Look after it

| What | How |
|---|---|
| Is it running? | `systemctl status chess-server` |
| What did it say? | `journalctl -u chess-server --since today` |
| Restart | `sudo systemctl restart chess-server` |
| Copies of the last three days | `sudo ls -l /var/lib/chess/backup/` |
| Make a copy now | `sudo systemctl start chess-backup` |

Keep the system up to date (`unattended-upgrades` does this by itself on Ubuntu). The daily copies are on the same
machine. They help against a broken file, not against a lost machine; that is what Hetzner's own backups are for.

## Privacy policy and source code

`/privacy` shows the policy once the server knows who runs it, and `/source` where the source code is. The app links to
both. Write this file, then restart:

```
sudo tee /etc/chess/owner.env <<'END'
CHESS_OWNER=Your Name
CHESS_CONTACT=you@example.com
CHESS_SOURCE=https://example.com/your-source
END
sudo chmod 600 /etc/chess/owner.env && sudo systemctl restart chess-server
```

The policy promises that safety copies are gone after 14 days. Do not keep snapshots of the machine for longer.

## Invite links that open the app

An invite link opens the app at once when the server says which app may do that. Add two lines to `/etc/chess/owner.env`, then
restart:

```
CHESS_APP=com.example.chess
CHESS_APP_CERTS=AB:CD:...,12:34:...
```

Do this **before** the app is installed: Android asks once, at the installation. Check first that
`https://chess.example.com/.well-known/assetlinks.json` shows your app. On a phone that has the app already, install or update it
again, or allow the address in Android's settings (Apps, the app, Open by default).

When everybody can get the app from Google Play, add `CHESS_APP_IN_STORE=yes`. Until then the page says that the app is still
being tested.

The second line has the SHA-256 fingerprints of all keys that sign the app, with commas and without spaces. For an app from
Google Play that is Google's key (Play Console, App signing). The app itself names the server in
`apps/mobile/android/app/src/main/AndroidManifest.xml`. Without these lines the link shows a page with the code.

## Go back to a copy

Everything after the copy is lost, and players who have deleted their data since are back. Put in the wanted date:

```
sudo bash /opt/chess/current/restore.sh 2026-01-31
```

It keeps the database from before in a folder it names. Delete that folder when all is well: it is no longer needed and
holds data about players. Players who had deleted theirs can do it once more on the web page `/delete` with their code.

## Remove it

```
sudo systemctl disable --now chess-server chess-backup.timer
sudo rm /etc/systemd/system/chess-server.service /etc/systemd/system/chess-backup.service /etc/systemd/system/chess-backup.timer
sudo rm -rf /etc/systemd/system/chess-server.service.d
sudo systemctl daemon-reload
sudo rm -r /opt/chess /etc/chess
```

With `--docker` also: `sudo ufw delete allow from 172.16.0.0/12 to 172.17.0.1 port 8787 proto tcp`

The last step deletes all games and players and cannot be undone: `sudo rm -r /var/lib/private/chess /var/lib/chess`

## What it stores about people

The chosen name and picture, a random player number, the moves and results of friend games, and when they were played.
Finished games are erased after 30 days, unused invites after a day, and a player at once when they ask for it or after
12 months without friend games. The moves of finished games stay for the friend without name and picture until the 30 days
are over. The daily copies keep deleted data up to three days longer, and Hetzner's own backups about a week more. Addresses (IP) are counted in memory to stop floods, and
never written down.
