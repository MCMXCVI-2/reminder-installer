#!/usr/bin/env bash
# One-off setup of the Mainframe phone view on an Ubuntu VPS behind a
# Cloudflare tunnel. Safe to run again (to update these files or change the port).
#
#   curl -fsSLO https://raw.githubusercontent.com/MCMXCVI-2/reminder-installer/phone-site/deploy/setup.sh
#   sudo bash setup.sh                # or: sudo PORT=8096 bash setup.sh
#
# What it does:
#   1. installs git (and nginx, if it isn't there yet)
#   2. adds a system user "mainframe-phone" that owns /var/www/mainframe-phone
#   3. installs mainframe-phone-update and a systemd timer that runs it every
#      two minutes, to switch to each new build published by CI
#   4. adds an nginx site on 127.0.0.1:$PORT only (default 8095); other nginx
#      sites are left alone, and nginx is only reloaded if `nginx -t` passes
# Then point the tunnel's public hostname at http://localhost:$PORT (printed at the end).
set -euo pipefail

PORT="${PORT:-8095}"
HOSTNAME_PUBLIC="mainframe.mcmxcvi.co.uk"
SOURCE="${MAINFRAME_PHONE_SOURCE:-https://github.com/MCMXCVI-2/reminder-installer.git}"
BASE="/var/www/mainframe-phone"

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
die() { printf '\n\033[31mStopped: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run it with sudo: sudo bash setup.sh"
command -v apt-get >/dev/null || die "this script is for Ubuntu or Debian"
[[ "$PORT" =~ ^[0-9]+$ ]] || die "PORT must be a number"

# The port must be free, unless it's this site's own from an earlier run.
if ss -ltnH "sport = :$PORT" | grep -q . && ! grep -qs "listen 127.0.0.1:$PORT;" /etc/nginx/sites-available/mainframe-phone /etc/nginx/conf.d/mainframe-phone.conf; then
  die "something already listens on port $PORT. Pick another: sudo PORT=8096 bash setup.sh"
fi

say "1/5 Packages"
missing=()
command -v git >/dev/null || missing+=(git)
command -v nginx >/dev/null || missing+=(nginx)
if [ ${#missing[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${missing[@]}"
else
  echo "git and nginx are already installed"
fi

say "2/5 User and folder"
if ! id mainframe-phone >/dev/null 2>&1; then
  useradd --system --no-create-home --home-dir "$BASE" --shell /usr/sbin/nologin mainframe-phone
  echo "added system user mainframe-phone"
fi
mkdir -p "$BASE"
chown mainframe-phone:mainframe-phone "$BASE"
chmod 755 "$BASE"

say "3/5 Updater and timer"
files="$(mktemp -d)"
trap 'rm -rf "$files"' EXIT
git clone -q --depth 1 --branch phone-site "$SOURCE" "$files/branch" || die "couldn't download the phone-site branch from GitHub"
src="$files/branch/deploy"
install -m 755 "$src/mainframe-phone-update" /usr/local/bin/mainframe-phone-update
install -m 644 "$src/mainframe-phone-update.service" /etc/systemd/system/mainframe-phone-update.service
install -m 644 "$src/mainframe-phone-update.timer" /etc/systemd/system/mainframe-phone-update.timer
systemctl daemon-reload
systemctl enable --now mainframe-phone-update.timer >/dev/null
# First build now, rather than in two minutes.
systemctl start mainframe-phone-update.service || die "the first download failed: journalctl -u mainframe-phone-update"
journalctl -u mainframe-phone-update --since "-2min" -o cat | tail -n 1

say "4/5 nginx on 127.0.0.1:$PORT"
if [ -d /etc/nginx/sites-available ] && [ -d /etc/nginx/sites-enabled ]; then
  conf=/etc/nginx/sites-available/mainframe-phone
  link=/etc/nginx/sites-enabled/mainframe-phone
else
  conf=/etc/nginx/conf.d/mainframe-phone.conf
  link=""
fi
backup=""
[ -f "$conf" ] && backup="$(mktemp)" && cp "$conf" "$backup"
sed "s/__PORT__/$PORT/" "$src/mainframe-phone.nginx.conf" > "$conf"
[ -n "$link" ] && ln -sfn "$conf" "$link"
if ! nginx -t 2>"$files/nginx-test"; then
  cat "$files/nginx-test" >&2
  # Put things back exactly as they were, so the other sites keep running.
  if [ -n "$backup" ]; then cp "$backup" "$conf"; else rm -f "$conf"; [ -n "$link" ] && rm -f "$link"; fi
  die "nginx rejected the new site (above). Nothing was reloaded and your other sites are untouched."
fi
systemctl reload nginx
echo "nginx reloaded"

say "5/5 Check"
sleep 1
code="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/" || true)"
[ "$code" = "200" ] || die "http://127.0.0.1:$PORT/ answered $code instead of 200"
echo "http://127.0.0.1:$PORT/ answers 200"

cat <<DONE

Done. Last step, in Cloudflare (whichever way your tunnel is set up):

  Dashboard (Zero Trust > Networks > Tunnels > your tunnel > Public hostname > Add):
    Subdomain: mainframe   Domain: mcmxcvi.co.uk   Type: HTTP   URL: localhost:$PORT

  Or config.yml on this VPS (add above the final "- service: http_status:404" line):
    - hostname: $HOSTNAME_PUBLIC
      service: http://localhost:$PORT
  then: cloudflared tunnel route dns <tunnel-name> $HOSTNAME_PUBLIC
  and:  sudo systemctl restart cloudflared

New builds install themselves within two minutes of CI publishing them.
  Status:   systemctl list-timers mainframe-phone-update.timer
  Log:      journalctl -u mainframe-phone-update -n 20
  Go back:  sudo -u mainframe-phone mainframe-phone-update --rollback
DONE
