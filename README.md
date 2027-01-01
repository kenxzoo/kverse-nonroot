# kverse-nonroot

Installer KVERSE Lite untuk container **tanpa root** (misalnya Pterodactyl). Tidak memakai `apt`, `systemd`, `sudo`, atau menulis ke `/etc`. Semua file ada di `~/kverse`.

## Jalankan langsung

Isi nilai berikut, lalu jalankan di shell container:

```bash
PANEL_DOMAIN=panel.domainmu.com \
ADMIN_EMAIL=kamu@email.com \
ADMIN_USER=admin \
ADMIN_PASS='minimal12karakter' \
TUNNEL_TOKEN='eyJ...' \
REDIS_URL='rediss://default:PASS@host:6379' \
bash <(curl -fsSL https://raw.githubusercontent.com/kenxzoo/kverse-nonroot/main/run.sh)
```

Setelah selesai, tambahkan route di Cloudflare Tunnel: hostname `PANEL_DOMAIN`, service `http://localhost:8080`.

Setelah container restart, jalankan `~/kverse/start-all.sh`.

## Isi repo

| File | Fungsi |
|---|---|
| `run.sh` | Mengunduh repo dan memanggil installer |
| `install-nonroot.sh` | Installer utama |
| `kverse.tar.gz` | Paket panel (dari `prebuilt/` repo kverse-lites) |
| `kenverse-daemon-nonroot` | Daemon yang sudah dipatch untuk mode non-root |
| `scripts/` | Proksi pengganti Caddy dan terjemahan |
| `db-scripts/` | Seed database, node lokal, setup role dan admin |

## Batasan

- Redis harus dari layanan eksternal lewat `REDIS_URL`.
- Server game berjalan sebagai user container, bukan user terpisah.
- Jangan menyewakan ke orang yang tidak dikenal, karena isolasinya lebih lemah daripada mode root.
