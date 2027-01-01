#!/usr/bin/env bash
# Mengunduh repo kverse-nonroot lalu langsung menjalankan installer.
# Semua nilai wajib lewat environment variable (tidak ada prompt).
#
#   PANEL_DOMAIN=panel.domainmu.com ADMIN_EMAIL=kamu@email.com ADMIN_USER=admin \
#   ADMIN_PASS='minimal12karakter' TUNNEL_TOKEN='eyJ...' \
#   REDIS_URL='rediss://default:PASS@host:6379' \
#   bash <(curl -fsSL https://raw.githubusercontent.com/kenxzoo/kverse-nonroot/main/run.sh)
set -euo pipefail

REPO=${KV_REPO:-kenxzoo/kverse-nonroot}
BRANCH=${KV_BRANCH:-main}

missing=()
for v in PANEL_DOMAIN ADMIN_EMAIL ADMIN_USER ADMIN_PASS TUNNEL_TOKEN REDIS_URL; do
  [[ -n ${!v:-} ]] || missing+=("$v")
done
if (( ${#missing[@]} )); then
  echo "[GAGAL] variabel belum diisi: ${missing[*]}" >&2
  exit 1
fi

DEST=$(mktemp -d "$HOME/kverse-nonroot-src.XXXXXX")
echo "Mengunduh $REPO ($BRANCH) ke $DEST ..."
if command -v git >/dev/null 2>&1; then
  git clone --depth 1 --branch "$BRANCH" "https://github.com/$REPO.git" "$DEST"
else
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/$BRANCH.tar.gz" | tar -xz -C "$DEST" --strip-components=1
fi

exec bash "$DEST/install-nonroot.sh"
