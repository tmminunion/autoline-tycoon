# TODO — Nufat Games (Flutter Android Arcade Hub)

> **Status Terakhir:** `v1.0.0+1` — Konektor WSS `mabar.nufat.id` siap pakai (`lib/services/nufat_ws_service.dart`).
> Lihat [`PLAN.md`](./PLAN.md) untuk arsitektur lengkap & kontrak WebSocket antar-game.

## Phase 1: Hub Arcade & Koleksi Game Native (Done)
- [x] Hub utama Nufat Games (`lib/screens/nufat_games_hub_screen.dart`) + Cloud WebView player (`web_game_player_screen.dart`)
- [x] Engine orientasi layar otomatis (`lib/utils/game_orientation.dart`) + 3D WebP game tile artwork (`lib/widgets/game_tile_artwork.dart`)
- [x] Audio SFX service (`lib/services/sound_service.dart`)
- [x] Arcade 60 FPS: Neon Striker / Autoline Tycoon (`lib/game/*`), Neon Dash (`neon_dash/`), Neon Block 3D (`neon_block/`), Fruit Merge (`fruit_merge/`), Water Sort (`water_sort/`)
- [x] Game Papan Offline/AI: Catur (`chess/`), Congklak 3D kayu (`congklak/`), Gaple 4 kursi (`gaple/`), Ludo (`ludo/`), Ular Tangga (`ular_tangga/`), Dam (`dam/`), Karambol (`karambol/`)

## Phase 2: Infrastruktur Multiplayer Online via WSS `mabar.nufat.id` (In Progress)
- [x] Endpoint server generic Pub/Sub `/ch/<app>/<channel>` aktif di Cloudflare Workers (`wss://mabar.nufat.id/ch/nufatgames/<game>-<room>`)
- [x] Konektor reusable `lib/services/nufat_ws_service.dart` (connect, sendEvent/sendJson, heartbeat 25 dtk, `onlineCount`, `fetchOnlineCount`, `generateRoomCode`)
- [x] Dokumentasi lintas sesi (`PLAN.md` & `TODO.md`)
- [ ] Widget dialog bersama `lib/widgets/online_room_dialog.dart` (Buat Room / Gabung Kode / Salin Kode / indikator online)
- [ ] Integrasi Online 1v1: **Catur** (`lib/games/chess/chess_screen.dart`)
- [ ] Integrasi Online 1v1: **Congklak** (`lib/games/congklak/congklak_screen.dart`)
- [ ] Integrasi Online 2–4 Pemain: **Gaple** (`lib/games/gaple/gaple_screen.dart`)
- [ ] Integrasi Online 2–4 Pemain: **Ludo**, **Ular Tangga**, **Dam**, dan **Karambol**
