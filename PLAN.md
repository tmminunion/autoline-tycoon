# PLAN — Nufat Games (Flutter Android Arcade Hub)

Dokumen arsitektur, peta file utama, dan kontrak layanan real-time untuk **Nufat Games** (`autoline_tycoon`) agar sesi pengembangan berikutnya bisa langsung melanjutkan tanpa mengulang dari awal.

---

## 1. Identitas & Lingkungan Proyek
- **Nama Aplikasi:** Nufat Games (`autoline_tycoon`)
- **Framework:** Flutter (`sdk: '>=3.3.0 <4.0.0'`, Material 3, Android target)
- **Direktori Lokal Termux:** `~/autoline-tycoon`
- **Pipeline Build:** GitHub Actions (`.github/workflows/`) — push ke `main` memicu build Android APK / Release otomatis. *(Gunakan `[skip ci]` pada pesan commit jika hanya mengubah `.md`.)*

---

## 2. Arsitektur & Peta File Utama

### Hub, Layar & Utilitas (`lib/screens/`, `lib/widgets/`, `lib/utils/`)
| File | Tanggung Jawab |
| :--- | :--- |
| `lib/main.dart` | Entry point aplikasi & tema utama Nufat Games. |
| `lib/screens/nufat_games_hub_screen.dart` | Beranda Hub Arcade menampilkan daftar game native & game cloud WebView. |
| `lib/screens/arcade_screen.dart` | Layar game Neon Striker / Autoline Tycoon 60 FPS (`lib/game/*`). |
| `lib/screens/web_game_player_screen.dart` | Pemutar game HTML5 / Cloud berbasis `webview_flutter`. |
| `lib/widgets/game_tile_artwork.dart` | Kartu & ikon 3D WebP untuk tiap game di Hub. |
| `lib/utils/game_orientation.dart` | Pengunci orientasi layar otomatis (portrait/landscape per game). |

### Layanan (`lib/services/`)
| File | Tanggung Jawab |
| :--- | :--- |
| `lib/services/remote_games_service.dart` | Pengambil daftar game cloud / konfigurasi remote. |
| `lib/services/sound_service.dart` | Pemutar audio SFX (`audioplayers`). |
| `lib/services/nufat_ws_service.dart` | **Konektor WebSocket Multiplayer reusable** ke `wss://mabar.nufat.id/ch/nufatgames/<game>-<room>` (zero extra dependency, pakai `dart:io` `WebSocket` + `http`). |

### Game Native (`lib/games/`)
| Folder | Jenis & Potensi Online |
| :--- | :--- |
| `chess/` | **Catur (1v1)** — kandidat prioritas 1 untuk mabar online (`gameId: 'chess'`). |
| `congklak/` | **Congklak 3D Kayu (1v1)** — kandidat prioritas 2 (`gameId: 'congklak'`). |
| `gaple/` | **Gaple 4 Kursi (2–4 Pemain)** — kandidat prioritas 3 (`gameId: 'gaple'`). |
| `ludo/` | **Ludo (2–4 Pemain)** (`gameId: 'ludo'`). |
| `ular_tangga/` | **Ular Tangga (2–4 Pemain)** (`gameId: 'ular_tangga'`). |
| `dam/` | **Dam / Checkers (1v1)** (`gameId: 'dam'`). |
| `karambol/` | **Karambol (1v1)** (`gameId: 'karambol'`). |
| `neon_block/`, `neon_dash/`, `fruit_merge/`, `water_sort/` | Game arcade single-player (bisa ditambahkan mode adu skor live opsional). |

---

## 3. Kontrak WSS Multiplayer (`NufatWsService` ↔ Cloudflare Worker `mabar.nufat.id`)

Server relay bersama di-host di Cloudflare Workers + Durable Objects (`ChannelHub`, repo `crate-buddies/server/mabar-worker/src/index.js`, domain resmi `mabar.nufat.id`).

- **WebSocket Endpoint:**
  `wss://mabar.nufat.id/ch/nufatgames/<game>-<room>?name=<nama_pemain>`
  - Contoh: `wss://mabar.nufat.id/ch/nufatgames/chess-AB12CD?name=Baim`
  - Parameter opsional `&key=<CHANNEL_API_KEY>` didukung jika server mengaktifkan kunci proteksi.
- **HTTP Helper Endpoints:**
  - `GET https://mabar.nufat.id/ch/nufatgames/<game>-<room>` → `{ "ok": true, "channel": "...", "online": N }` (dipakai `NufatWsService.fetchOnlineCount()`).
  - `POST https://mabar.nufat.id/ch/nufatgames/<game>-<room>` → broadcast payload JSON dari backend ke semua klien online.
- **Konvensi Paket JSON Standar Nufat Games:**
  - Dari server otomatis:
    - `{"t":"connected","channel":"...","name":"...","online":N}`
    - `{"t":"presence","online":N}`
    - `{"t":"pong"}` (balasan heartbeat tiap 25 detik)
  - Antar-pemain (dikirim via `ws.sendEvent(type, data)`):
    - `{"t":"join","name":"...","seat":0}` — klaim kursi / handshake awal (host = pemain pertama saat `online == 1`).
    - `{"t":"move", ...}` — langkah turn-based (mis. `{from, to}` di Catur, `{pit}` di Congklak, `{tile, side}` di Gaple).
    - `{"t":"state", ...}` — snapshot otoritatif dari Host untuk sinkronisasi ulang.
    - `{"t":"rematch"}` — ajakan main ulang.
    - `{"t":"chat","from":"...","text":"..."}` — quick chat / emote.

---

## 4. Rencana Tahap Berikutnya
1. Buat widget bersama `lib/widgets/online_room_dialog.dart` (input Nama, Buat Room dengan kode 6 karakter via `NufatWsService.generateRoomCode()`, Gabung Room + tampil status online).
2. Integrasikan mode **Main Online (WSS)** bertahap: **Catur** → **Congklak** → **Gaple** → **Ludo / Dam / Ular Tangga / Karambol**.
3. Pastikan setiap game tetap 100% bisa dimainkan **Offline vs AI** jika pemain tidak memilih mode online.
