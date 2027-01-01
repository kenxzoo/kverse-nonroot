#!/usr/bin/env bash
# Mengunduh repo kverse-nonroot lalu menjalankan installer.
# Nilai yang belum diisi lewat environment variable akan ditanyakan satu per satu.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kenxzoo/kverse-nonroot/main/run.sh)
set -euo pipefail

REPO=${KV_REPO:-kenxzoo/kverse-nonroot}
BRANCH=${KV_BRANCH:-main}

[[ -r /dev/tty ]] || { echo "[GAGAL] tidak ada terminal untuk bertanya. Isi variabel lewat environment." >&2; exit 1; }

# ask <nama_var> <pertanyaan> [secret]
ask() {
  local var=$1 text=$2 secret=${3:-}
  [[ -n ${!var:-} ]] && return 0
  local val
  if [[ -n $secret ]]; then
    read -rsp "$text: " val < /dev/tty; echo
  else
    read -rp "$text: " val < /dev/tty
  fi
  [[ -n $val ]] || { echo "[GAGAL] $var tidak boleh kosong" >&2; exit 1; }
  printf -v "$var" '%s' "$val"
  export "$var"
}

ask PANEL_DOMAIN  "Domain panel (contoh panel.domainmu.com)"
ask ADMIN_EMAIL   "Email admin"
ask ADMIN_USER    "Username admin"
ask ADMIN_PASS    "Password admin (minimal 12 karakter, tidak ditampilkan)" secret
ask TUNNEL_TOKEN  "Token Cloudflare Tunnel (tidak ditampilkan)" secret
ask REDIS_URL     "REDIS_URL (contoh rediss://default:PASS@host:6379)"

DEST=$(mktemp -d "$HOME/kverse-nonroot-src.XXXXXX")
echo "Mengunduh $REPO ($BRANCH) ke $DEST ..."
if command -v git >/dev/null 2>&1; then
  git clone --depth 1 --branch "$BRANCH" "https://github.com/$REPO.git" "$DEST"
else
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/$BRANCH.tar.gz" | tar -xz -C "$DEST" --strip-components=1
fi

exec bash "$DEST/install-nonroot.sh"
