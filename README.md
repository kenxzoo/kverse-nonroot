# kverse-nonroot

Installer KVERSE Lite untuk container **tanpa root** (misalnya Pterodactyl). Tidak memakai `apt`, `systemd`, `sudo`, atau menulis ke `/etc`. Semua file ada di `~/kverse`.

## Jalankan langsung

Di shell container, jalankan:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/kenxzoo/kverse-nonroot/main/run.sh)
```

Script akan menanyakan satu per satu: domain panel, email admin, username admin, password admin, token Cloudflare Tunnel, dan `REDIS_URL`. Password dan token tidak ditampilkan saat diketik.

Setelah selesai, tambahkan route di Cloudflare Tunnel: hostname sesuai domain panel, service `http://localhost:8080`.

Setelah container restart, jalankan `~/kverse/start-all.sh`.

## Isi repo

| File | Fungsi |
|---|---|
| `run.sh` | Menanyakan nilai, mengunduh repo, lalu memanggil installer |
| `install-nonroot.sh` | Installer utama |
| `kverse.tar.gz` | Paket panel (dari `prebuilt/` repo kverse-lites) |
| `kenverse-daemon-nonroot` | Daemon yang sudah dipatch untuk mode non-root |
| `scripts/` | Proksi pengganti Caddy dan terjemahan |
| `db-scripts/` | Seed database, node lokal, setup role dan admin |

## Batasan

- Redis harus dari layanan eksternal lewat `REDIS_URL`.
- Server game berjalan sebagai user container, bukan user terpisah.
- Jangan menyewakan ke orang yang tidak dikenal, karena isolasinya lebih lemah daripada mode root.
