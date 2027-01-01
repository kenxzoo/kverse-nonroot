#!/usr/bin/env bash
# KVERSE Lite, mode non-root (kverse-nonroot).
# Untuk container tanpa root, misalnya Pterodactyl. Tidak memakai apt, systemd, sudo,
# atau menulis ke /etc. Semua file ada di $KV_ROOT (default ~/kverse).
#
# Pemakaian (semua nilai lewat environment, tanpa prompt):
#   PANEL_DOMAIN=panel.domainmu.com ADMIN_EMAIL=a@b.com ADMIN_USER=admin \
#   ADMIN_PASS='minimal12karakter' TUNNEL_TOKEN='eyJ...' \
#   REDIS_URL='rediss://default:PASS@host:6379' bash install-nonroot.sh
set -euo pipefail

BUNDLE=$(cd "$(dirname "$0")" && pwd)
ROOT=${KV_ROOT:-$HOME/kverse}
PANEL_DOMAIN=${PANEL_DOMAIN:?isi PANEL_DOMAIN, contoh panel.domainmu.com}
ADMIN_EMAIL=${ADMIN_EMAIL:?isi ADMIN_EMAIL}
ADMIN_USER=${ADMIN_USER:?isi ADMIN_USER}
ADMIN_PASS=${ADMIN_PASS:?isi ADMIN_PASS (minimal 12 karakter)}
TUNNEL_TOKEN=${TUNNEL_TOKEN:?isi TUNNEL_TOKEN Cloudflare (diawali eyJ)}
REDIS_URL=${REDIS_URL:?isi REDIS_URL, contoh rediss://default:PASS@host:6379}
PG_PORT=${PG_PORT:-5433}
ENVF=$ROOT/.env

say(){ printf '\n== %s ==\n' "$*"; }
die(){ echo "[GAGAL] $*" >&2; exit 1; }
rnd(){ node -e "process.stdout.write(require('crypto').randomBytes($1).toString('hex'))"; }
envget(){ grep "^$1=" "$ENVF" 2>/dev/null | head -1 | cut -d= -f2- || true; }

# ── Validasi ──
[[ $PANEL_DOMAIN =~ ^([a-z0-9-]+\.)+[a-z]{2,}$ ]] || die "PANEL_DOMAIN tidak valid"
[[ $ADMIN_EMAIL =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]] || die "ADMIN_EMAIL tidak valid"
[[ $ADMIN_USER =~ ^[A-Za-z0-9_.-]{3,32}$ ]] || die "ADMIN_USER tidak valid"
(( ${#ADMIN_PASS} >= 12 )) || die "ADMIN_PASS minimal 12 karakter"
[[ $TUNNEL_TOKEN =~ ^eyJ[A-Za-z0-9+/=_-]{20,}$ ]] || die "TUNNEL_TOKEN tidak valid"
[[ $REDIS_URL =~ ^rediss?:// ]] || die "REDIS_URL harus diawali redis:// atau rediss://"
[[ $(uname -m) == x86_64 ]] || die "hanya x86_64"
command -v node >/dev/null || die "node tidak ditemukan"
node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 20 ? 0 : 1)' \
  || die "butuh Node.js 20 atau lebih baru (sekarang $(node -v))"
command -v npm >/dev/null || die "npm tidak ditemukan"
[[ -f $BUNDLE/kverse.tar.gz ]] || die "kverse.tar.gz tidak ada di $BUNDLE"
[[ -f $BUNDLE/kenverse-daemon-nonroot ]] || die "kenverse-daemon-nonroot tidak ada di $BUNDLE"

mkdir -p "$ROOT"/{app,db,pgpkg,pg,bin,data,run,logs,scripts,daemon-bin}
chmod 755 "$ROOT"
export KV_ROOT=$ROOT

# ── Secret (dipakai ulang kalau sudah ada) ──
if [[ ! -f $ENVF ]]; then
  ( umask 077; cat > "$ENVF" <<E
DB_PASSWORD=$(rnd 24)
AUTH_SECRET=$(rnd 32)
ENCRYPTION_KEY=$(rnd 32)
WS_JWT_SECRET=$(rnd 32)
E
  )
fi
DB_PASSWORD=$(envget DB_PASSWORD)
[[ -n $DB_PASSWORD ]] || die "DB_PASSWORD kosong di $ENVF"
DATABASE_URL="postgresql://kverse:$DB_PASSWORD@127.0.0.1:$PG_PORT/kverse"
export DB_PASSWORD PG_PORT DATABASE_URL ADMIN_EMAIL ADMIN_USER ADMIN_PASS

# ── Paket panel ──
say "Menyalin paket panel"
rm -rf "$ROOT/app" && mkdir -p "$ROOT/app"
tar -xzf "$BUNDLE/kverse.tar.gz" -C "$ROOT/app"
cp "$BUNDLE/kenverse-daemon-nonroot" "$ROOT/bin/kenverse-daemon"
chmod 755 "$ROOT/bin/kenverse-daemon"
cp "$BUNDLE/kenverse-daemon-nonroot" "$ROOT/daemon-bin/kenverse-daemon-linux-amd64"
cp "$BUNDLE"/scripts/*.mjs "$ROOT/scripts/"
cp "$BUNDLE"/db-scripts/*.mjs "$ROOT/db/"

NEXT=$(dirname "$(find "$ROOT/app/apps/web" -type d -path '*/.next/static' | head -1)")
[[ -d $NEXT/static ]] || die "folder .next/static tidak ditemukan di paket"

# Perbaikan tombol bahasa/tema di HP (sama dengan install.sh)
for css in "$NEXT"/static/css/*.css; do
  [[ -f $css ]] || continue
  old=$(basename "$css" .css)
  echo '.absolute.right-4.top-4.z-10{z-index:50}' >> "$css"
  mv "$css" "${css%.css}-kv1.css"
  grep -rlF "$old.css" "$NEXT" | xargs -r sed -i "s/$old\.css/$old-kv1.css/g"
done

# Terjemahan 10 bahasa
node "$ROOT/scripts/lang.mjs" "$NEXT"

# ── cloudflared (binary tunggal, tanpa apt) ──
CF=$ROOT/bin/cloudflared
if [[ ! -x $CF ]]; then
  say "Mengunduh cloudflared"
  node -e '
    const fs = require("fs");
    fetch("https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64")
      .then(async (r) => { if (!r.ok) throw new Error("HTTP " + r.status); fs.writeFileSync(process.argv[1], Buffer.from(await r.arrayBuffer())); })
      .catch((e) => { console.error("gagal unduh cloudflared: " + e.message); process.exit(1); });
  ' "$CF"
  chmod 755 "$CF"
fi

# ── PostgreSQL embedded (binary dari npm, tanpa root) ──
say "Menyiapkan PostgreSQL embedded"
PGBIN=$ROOT/pgpkg/node_modules/@embedded-postgres/linux-x64/native/bin
if [[ ! -x $PGBIN/postgres ]]; then
  (cd "$ROOT/pgpkg" && { [[ -f package.json ]] || npm init -y >/dev/null; } \
    && npm install --no-audit --no-fund --loglevel=error embedded-postgres@17.12.0-beta.19)
fi
[[ -x $PGBIN/initdb ]] || die "binary PostgreSQL tidak ditemukan di $PGBIN"
if [[ ! -f $ROOT/pg/data/PG_VERSION ]]; then
  printf '%s' "$DB_PASSWORD" > "$ROOT/pg/pwfile"
  "$PGBIN/initdb" -D "$ROOT/pg/data" -U postgres --pwfile="$ROOT/pg/pwfile" -A scram-sha-256 >/dev/null
  rm -f "$ROOT/pg/pwfile"
fi
if ! "$PGBIN/pg_ctl" -D "$ROOT/pg/data" status >/dev/null 2>&1; then
  "$PGBIN/pg_ctl" -D "$ROOT/pg/data" \
    -o "-p $PG_PORT -k $ROOT/run -c listen_addresses=127.0.0.1" \
    -l "$ROOT/logs/postgres.log" -w start >/dev/null
fi

# ── Dependensi Prisma & helper ──
say "Memasang dependensi database"
(cd "$ROOT/db" && { [[ -f package.json ]] || npm init -y >/dev/null; } && npm install --no-audit --no-fund --loglevel=error \
  prisma@5.22.0 @prisma/client@5.22.0 pg@8 hash-wasm@4)
(cd "$ROOT/db" && node db-setup.mjs role)

SCHEMA=$(find "$ROOT/app/apps/web/.next/standalone" -path '*/.prisma/client/schema.prisma' | head -1)
[[ -n $SCHEMA ]] || die "schema.prisma tidak ada di paket"
cp "$SCHEMA" "$ROOT/db/schema.prisma"
(cd "$ROOT/db" && ./node_modules/.bin/prisma db push --schema schema.prisma --skip-generate >/dev/null)
LIB=$(find "$ROOT/db/node_modules" -name 'libquery_engine-debian-openssl-3*.so.node' | head -1)
[[ -n $LIB ]] || die "engine Prisma tidak ditemukan"
cp "$LIB" "$(dirname "$SCHEMA")/"
(cd "$ROOT/db" && ./node_modules/.bin/prisma generate --schema schema.prisma >/dev/null)
(cd "$ROOT/db" && node db-setup.mjs admin)
(cd "$ROOT/db" && node seed.mjs && node local-node.mjs)
unset ADMIN_PASS

# ── .env ──
say "Menulis konfigurasi"
sed -i '/^\(APP_URL\|DATABASE_URL\|REDIS_URL\|NODE_ENV\|TRUST_PROXY_HOPS\|TUNNEL_TOKEN\|DAEMON_BIN_DIR\)=/d' "$ENVF"
cat >> "$ENVF" <<E
APP_URL=https://$PANEL_DOMAIN
DATABASE_URL=$DATABASE_URL
REDIS_URL=$REDIS_URL
NODE_ENV=production
TRUST_PROXY_HOPS=1
TUNNEL_TOKEN=$TUNNEL_TOKEN
DAEMON_BIN_DIR=$ROOT/daemon-bin
E
chmod 600 "$ENVF"

# ── Skrip jalan ──
WEB=$(dirname "$(find "$ROOT/app/apps/web/.next/standalone" -name server.js -not -path '*/node_modules/*' | head -1)")
NODE=$(command -v node)
write(){ cat > "$1"; sed -i "s#__ROOT__#$ROOT#g; s#__NODE__#$NODE#g; s#__WEB__#$WEB#g; s#__CF__#$CF#g; s#__ENVF__#$ENVF#g" "$1"; chmod 700 "$1"; }

write "$ROOT/run-web.sh" <<'R'
#!/bin/sh
echo $$ > __ROOT__/run/web.pid
set -a; . __ENVF__; set +a
export PORT=3000 HOSTNAME=127.0.0.1
cd __WEB__ && exec __NODE__ server.js
R
write "$ROOT/run-gateway.sh" <<'R'
#!/bin/sh
echo $$ > __ROOT__/run/gateway.pid
set -a; . __ENVF__; set +a
export PORT=4000
exec __NODE__ __ROOT__/app/apps/gateway/dist/index.mjs
R
write "$ROOT/run-proxy.sh" <<'R'
#!/bin/sh
echo $$ > __ROOT__/run/proxy.pid
exec __NODE__ __ROOT__/scripts/proxy.mjs
R
write "$ROOT/run-daemon.sh" <<'R'
#!/bin/sh
echo $$ > __ROOT__/run/daemon.pid
exec __ROOT__/bin/kenverse-daemon -config __ROOT__/daemon.json
R
write "$ROOT/run-tunnel.sh" <<'R'
#!/bin/sh
echo $$ > __ROOT__/run/tunnel.pid
set -a; . __ENVF__; set +a
exec __CF__ tunnel --no-autoupdate run
R
write "$ROOT/loop.sh" <<'L'
#!/bin/sh
# Menjalankan satu layanan dan menghidupkannya lagi kalau mati. Pemakaian: loop.sh <nama>
echo $$ > __ROOT__/run/$1.loop.pid
while true; do __ROOT__/run-$1.sh >> __ROOT__/logs/$1.log 2>&1; sleep 3; done
L
write "$ROOT/start-all.sh" <<'S'
#!/bin/sh
# Menjalankan semua layanan KVERSE. Aman dijalankan ulang: yang lama dihentikan dulu.
ROOT=__ROOT__
PGBIN=__ROOT__/pgpkg/node_modules/@embedded-postgres/linux-x64/native/bin
for f in "$ROOT"/run/*.loop.pid "$ROOT"/run/*.pid; do
  [ -f "$f" ] || continue
  kill "$(cat "$f")" 2>/dev/null || true
  rm -f "$f"
done
sleep 2
"$PGBIN/pg_ctl" -D "$ROOT/pg/data" status >/dev/null 2>&1 || \
  "$PGBIN/pg_ctl" -D "$ROOT/pg/data" -o "-p __PGPORT__ -k $ROOT/run -c listen_addresses=127.0.0.1" -l "$ROOT/logs/postgres.log" -w start >/dev/null
for s in web gateway proxy daemon tunnel; do
  nohup "$ROOT/loop.sh" "$s" >/dev/null 2>&1 </dev/null &
done
echo "Layanan dijalankan. Log: $ROOT/logs"
S
sed -i "s#__PGPORT__#$PG_PORT#g" "$ROOT/start-all.sh"
chmod 700 "$ROOT/start-all.sh"

say "Menjalankan panel"
"$ROOT/start-all.sh"

say "Mengecek hasil"
for i in $(seq 1 90); do
  node -e 'fetch("http://127.0.0.1:8080/login").then((r) => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))' && break
  sleep 1
done
node -e 'fetch("http://127.0.0.1:8080/login").then((r) => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))' \
  || die "web belum jalan. Cek $ROOT/logs/web.log"
echo "  web jalan"
for i in $(seq 1 30); do
  grep -q "Registered tunnel connection" "$ROOT/logs/tunnel.log" 2>/dev/null && { echo "  tunnel tersambung"; break; }
  sleep 1
done

cat <<E

══════════════ INSTALASI SELESAI (non-root) ══════════════
LANGKAH TERAKHIR (sekali saja, di Cloudflare):
  Networking > Tunnels > tunnel kamu > Routes > Add route > Published application
    Hostname : $PANEL_DOMAIN
    Service  : http://localhost:8080

LOGIN
  Alamat   : https://$PANEL_DOMAIN
  Username : $ADMIN_USER  (atau $ADMIN_EMAIL)

PERINTAH BERGUNA
  Restart : $ROOT/start-all.sh   (wajib setelah container restart)
  Log     : tail -f $ROOT/logs/*.log
E
