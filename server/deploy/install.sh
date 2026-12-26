#!/bin/bash
# Installs or updates the chess game server. Run as root in the unpacked folder:
#   bash install.sh chess.example.com           the server alone
#   bash install.sh chess.example.com --caddy   also Caddy for https, if no other web server is running
#   bash install.sh chess.example.com --docker  the web server of this machine runs in a Docker container
# Running it again updates the server. It changes only /opt/chess, /etc/chess, /var/lib/chess and three units named chess-*;
# with --caddy also Caddy's own settings, and only if nobody has changed them. It installs the package libatomic1 if Node
# needs it. To remove everything: see README.md.
set -euo pipefail
umask 022
# Packages are added without questions, and without restarting anything else on this machine.
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1

NODE=v26.15.1
SHA_x64=@SHA_x64@
SHA_arm64=@SHA_arm64@
PORT=8787
# Docker takes its inner networks from here unless told otherwise.
INNER=172.16.0.0/12

say() { echo "== $*"; }
stop() { echo "STOPPED: $*" >&2; exit 1; }

DOMAIN=${1:-}; CADDY=no; DOCKER=no; HOST=127.0.0.1
case "${2:-}" in
  "") ;;
  --caddy) CADDY=yes;;
  --docker) DOCKER=yes;;
  *) stop "unknown: $2";;
esac
[[ $DOMAIN =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || stop "give the address, for example: bash install.sh chess.example.com"
[ "$(id -u)" = 0 ] || stop "please run it as root (sudo bash install.sh ...)"
[ -d /run/systemd/system ] || stop "this system does not use systemd"
cd "$(dirname "$(readlink -f "$0")")"
[ -f chess-server.mjs ] || stop "chess-server.mjs is not here; unpack the whole archive"
for tool in curl tar xz sha256sum ss; do command -v $tool > /dev/null || stop "please install: $tool"; done
if [ $DOCKER = yes ]; then
  # Docker's own inner address: containers reach it, the internet does not.
  HOST=$(ip -4 -o addr show docker0 2> /dev/null | sed -n 's/.* inet \([0-9.]*\).*/\1/p' || true)
  [ -n "$HOST" ] || stop "Docker's network docker0 is not here"
fi
case $(uname -m) in
  x86_64) ARCH=x64 SHA=$SHA_x64;;
  aarch64) ARCH=arm64 SHA=$SHA_arm64;;
  *) stop "no Node for $(uname -m)";;
esac
if ! systemctl is-active -q chess-server && [ -n "$(ss -Hltn "sport = :$PORT")" ]; then
  stop "port $PORT is used by another program: $(ss -Hltnp "sport = :$PORT")"
fi

# Node, in its own folder. Another Node on this machine is not touched.
if [ ! -x /opt/chess/node-$NODE/bin/node ]; then
  file=node-$NODE-linux-$ARCH.tar.xz
  if [ ! -f $file ]; then
    say "Downloading Node $NODE from nodejs.org"
    curl -fsSL --proto '=https' -o $file.part https://nodejs.org/dist/$NODE/$file
    mv $file.part $file
  fi
  echo "$SHA  $file" | sha256sum -c --quiet - || stop "$file is not what nodejs.org published; delete it and try again"
  mkdir -p /opt/chess
  rm -rf /opt/chess/node-$NODE.new
  mkdir /opt/chess/node-$NODE.new
  tar -xJf $file -C /opt/chess/node-$NODE.new --strip-components=1 --no-same-owner
  mv /opt/chess/node-$NODE.new /opt/chess/node-$NODE
fi

chmod 755 /opt/chess /opt/chess/node-$NODE
works() { /opt/chess/node-$NODE/bin/node --version > /dev/null 2>&1; }
if ! works; then
  say "Installing libatomic1, which Node needs"
  if command -v apt-get > /dev/null; then
    apt-get update -q > /dev/null || true
    apt-get install -y -q libatomic1 > /dev/null || true
  fi
  works || stop "Node does not run here: $(/opt/chess/node-$NODE/bin/node --version 2>&1 | head -1)"
fi

RELEASE=/opt/chess/release-$(sha256sum chess-server.mjs | cut -c1-12)
say "Installing $RELEASE"
mkdir -p $RELEASE /etc/chess
install -m 644 chess-server.mjs README.md LICENSE restore.sh $RELEASE/
UNITS=/etc/systemd/system
# From 127.0.0.1, because Docker changes the sender of what this machine sends to Docker's own address.
answers() {
  curl -fsS -m 2 --interface 127.0.0.1 "http://$(sed -n 's/^CHESS_HOST=//p' /etc/chess/server.env):$PORT/health" > /dev/null 2>&1
}
if [ -d /etc/chess/before ] && answers; then rm -rf /etc/chess/before; fi
# What works now, for going back. If a run was cut off, what it had saved is still what works.
if [ ! -d /etc/chess/before ]; then
  rm -rf /etc/chess/before.new
  mkdir /etc/chess/before.new
  readlink /opt/chess/current > /etc/chess/before.new/release || true
  readlink /opt/chess/node > /etc/chess/before.new/node || true
  for old in /etc/chess/server.env $UNITS/chess-server.service $UNITS/chess-backup.service $UNITS/chess-backup.timer $UNITS/chess-server.service.d; do
    [ ! -e $old ] || cp -rp $old /etc/chess/before.new/
  done
  mv /etc/chess/before.new /etc/chess/before
fi
before=$(cat /etc/chess/before/release)
nodeBefore=$(cat /etc/chess/before/node)
{
  printf 'CHESS_ORIGIN=https://%s\nCHESS_HOST=%s\nCHESS_PORT=%s\n' "$DOMAIN" "$HOST" "$PORT"
  [ $DOCKER = no ] || echo "CHESS_PROXY=$INNER"
} > /etc/chess/server.env
extra=$UNITS/chess-server.service.d
if [ $DOCKER = yes ]; then
  mkdir -p $extra
  printf '[Unit]\nAfter=docker.service\n\n[Service]\nIPAddressAllow=%s\n' "$INNER" > $extra/docker.conf
  if command -v ufw > /dev/null && ufw status | grep -q '^Status: active'; then
    ufw allow from $INNER to "$HOST" port $PORT proto tcp comment 'chess: only from Docker' > /dev/null
  fi
else
  rm -rf $extra
fi
install -m 644 chess-server.service chess-backup.service chess-backup.timer $UNITS/
systemctl daemon-reload

switch() { ln -sfn "$1" /opt/chess/current.new && mv -T /opt/chess/current.new /opt/chess/current; }
switchNode() { ln -sfn "$1" /opt/chess/node.new && mv -T /opt/chess/node.new /opt/chess/node; }
healthy() {
  for _ in $(seq 40); do
    # The new process, not the old one that is just ending.
    if [ "$(systemctl show -P MainPID chess-server)" != "$1" ] && answers; then
      sleep 2
      answers && return 0
    fi
    sleep .5
  done
  return 1
}

old=$(systemctl show -P MainPID chess-server)
switchNode /opt/chess/node-$NODE
switch $RELEASE
systemctl enable -q chess-server chess-backup.timer
systemctl restart chess-server chess-backup.timer
if ! healthy "$old"; then
  journalctl -u chess-server -n 20 --no-pager >&2 || true
  if [ -n "$before" ]; then
    say "The new version does not work; going back to $before"
    switch "$before"; switchNode "$nodeBefore"
    cp -p /etc/chess/before/server.env /etc/chess/server.env
    rm -rf $extra
    cp -rp /etc/chess/before/chess-* $UNITS/
    systemctl daemon-reload
    systemctl restart chess-server
    if healthy none; then
      rm -rf /etc/chess/before
      stop "the old version is running again; the lines above say what went wrong"
    fi
  fi
  systemctl disable -q --now chess-server chess-backup.timer
  stop "the server does not start; the lines above say why"
fi
rm -rf /etc/chess/before
# The one before stays for going back; older ones go.
for old in /opt/chess/release-*; do [ "$old" = "$RELEASE" ] || [ "$old" = "$before" ] || rm -rf "$old"; done
for old in /opt/chess/node-*; do [ "$old" = "/opt/chess/node-$NODE" ] || [ "$old" = "$nodeBefore" ] || rm -rf "$old"; done
say "The game server is running"

web=$(ss -Hltnp '( sport = :80 or sport = :443 )' | grep -o '"[^"]*"' | sort -u | tr -d '"' | tr '\n' ' ' || true)
if [ $CADDY = yes ] && { [ -z "$web" ] || [ "$web" = "caddy " ]; }; then
  conf=/etc/caddy/Caddyfile
  ours=no
  if ! command -v caddy > /dev/null && [ ! -e $conf ]; then
    say "Installing Caddy"
    apt-get update -q > /dev/null || true
    apt-get install -y -q caddy > /dev/null ||
      stop "the game server runs, but this system offers no Caddy; use Ubuntu 24.04 or Debian 12 and newer, or nginx (README.md)"
    ours=yes
  elif dpkg-query -W -f='${db:Status-Status}' caddy 2> /dev/null | grep -qx installed && [ -z "$(dpkg --verify caddy 2>&1)" ]; then
    # Installed, but nobody has set it up.
    ours=yes
  fi
  if grep -q "^$DOMAIN {" $conf 2> /dev/null; then
    say "Caddy knows $DOMAIN already"
  elif [ $ours = no ]; then
    stop "Caddy was set up here before, so nothing was changed. Please add this to $conf, then run: systemctl reload caddy"$'\n\n'"$(sed "s/chess.example.com/$DOMAIN/" Caddyfile)"
  else
    cp -p $conf $conf.before-chess
    sed "s/chess.example.com/$DOMAIN/" Caddyfile > $conf
  fi
  caddy validate --adapter caddyfile --config $conf > /dev/null 2>&1 || stop "Caddy does not accept $conf"
  systemctl enable -q caddy
  systemctl reload-or-restart caddy
  say "Caddy is set up. Once $DOMAIN points to this server, https://$DOMAIN/delete shows a page"
elif [ $DOCKER = yes ]; then
  say "Next: send $DOMAIN to $HOST:$PORT in the web server's settings; README.md says how"
elif [ -n "$web" ]; then
  say "Already on the web ports: $web- nothing was changed there. README.md says what to add for $DOMAIN"
else
  say "Next: a web server for https. The easiest: bash install.sh $DOMAIN --caddy"
fi
