# Wireless Android Auto — implementation investigation (2026-12-16)

Why this matters: on a head unit with a **single USB data port** (e.g. a 2021 Ioniq 5 Gen5W),
NDG's phone-driven features (cluster TBT, windshield HUD, Maps→preconditioning) cannot run, because the
stick must stay inserted (CAN record + CAN transmit stop on unplug) **and** wired Android Auto needs the
phone on the same port. **Wireless AA is the unlock**: the phone moves to Wi-Fi, the port stays free for the
stick, and every feature runs at once.

This note records what is implemented, what is proven, and the recommended path. It is an assessment of
existing code + external references; nothing here was tested on a car in this session.

## TL;DR
- Wireless AA is **achievable on this exact platform** (Ioniq 5 Gen5W `260128`) — demonstrated two ways.
- NDG already ships a **RAM-only native-receiver** implementation (`modules/android-auto/wireless.sh` +
  `bin/ndg_aa_native.so` + `bin/ndg_vbtd_bridge.so`). Its injector fingerprint-gates **match the Ioniq 5**
  (see below), so it should arm on this car. It is marked **"in progress"** (full on-car phone session not
  conclusively confirmed; developed on the Inster).
- Fidel10/rastalr's **patched-liblinux** method **is confirmed working on an Ioniq 5** (2026-12-11), but it is
  **not RAM-only** and **conflicts with NDG's injector/shims** — so it would give wireless AA at the cost of
  NDG's TBT/EV features. Use it only as a reference / fallback.

## The `:5288` gate, and why it is not actually a wall
The vendor builds a `TcpServer` for wireless AA but never starts it: `PersistenceInterface::GetSupportWirelessAA()`
is a stub `xor eax,eax; ret` (returns 0), so `ProjectionDeviceStateManager` never treats AA as wireless and
nobody calls `setWifiConnectionInfo`. Two ways around it:

### A. NDG native-receiver (RAM-only) — opens the factory `:5288`
`modules/android-auto/wireless.sh`, binaries `ndg_aa_native.so` + `ndg_vbtd_bridge.so`:
1. Inject `ndg_aa_native.so` into `AppProjection` (ptrace, no disk patch). Call the vendor's own
   `CAndroidAutoMain::setWifiConnectionInfo(path, WifiInfo)` with a **PTY** as the RFCOMM stream and set
   `DeviceManager+0x79 mWifiService ≠ 0`. The vendor chain then runs:
   `setWifiConnectionInfo → startBluetoothConnection → RfcommManager::start → startReadingMessages`
   (VersionRequest 4) → on `VersionResponse(5) status 0` → `sendStartWifiRequest → startTcpConnection →
   TcpServer::start(ip, port)` → **binds `:5288`** with the firmware TLS certs. (Why it never opened before:
   nobody fed it a stream + `mWifiService`.)
2. `ndg_vbtd_bridge.so` hooks `vbtd` `eventHandlerMap[0x2916]` (one validated functor pointer-swap, restored on
   disarm, **no vbtd restart**) to forward SPP RX to `/run/ndg_aa/spp.sock`, TX via `BrcmSpp_send`, and assert
   `UIPC_Ioctl(RX_READY=8)` (otherwise BSA drops the RX bytes).
3. WPP channel-list fix: the HU sends `CHANNELS_5GHZ_ONLY` with no channel list → phone answers
   `WifiVersionResponse -8`; NDG appends field 4 = `[5745]` to the HU→phone frame so the phone answers status 0.
4. AP = `wpa_supplicant mode=2`, 5 GHz ch149 (`10.10.0.1`), `udhcpd` DHCP, firewall allowing `:5288` only from
   `10.10.0.0/24`. All in process memory + `/run` tmpfs + iptables — **nothing on disk**.

Modes (`NDG_AA_MODE`): `selftest` (PTY plays the phone, verifies `:5288` opens on `127.0.0.1`, **no Wi-Fi/phone**,
~1 min), `full` (real AP + paired phone, holds the session), `wired` (just the DPI / first-use-notice helper for
the USB cable). Evidence: `evidence/aa-native-receiver-stage1.md`, `evidence/vbtd-aa-spp-gate.md`.

### B. Fidel10/rastalr patched-liblinux — relocates the server to `:5278`
Patch `liblinux-head-unit.so` so the core's `TcpServer` binds `0.0.0.0:5278`; run `aa_relay :5277 → :5278`; the
phone gets `AP:5277` in the WPP response. Confirmed on the owner's Ioniq 5 on 2026-12-11 (a long TLS session
"behaved like wired AA"). See Fidel10 `docs/12-aa-wireless-findings.md`, `docs/16-aa-working-2026-12-11.md`.
**Not RAM-only** (lib patch on disk) and **conflicts with a native injector** (two APs on `wlan0`; the patched
lib/vbtd fail NDG's byte-guarded landmark checks) — Fidel10 says explicitly: *do not combine the two*.

## Does NDG's native path fit the Ioniq 5? Evidence says yes
`wireless.sh` refuses on any fingerprint mismatch. All four expected hashes match this car:

| Binary | NDG `EXP_*` | Match evidence |
|---|---|---|
| `AppProjection` | `8f0096bc…` | Fidel10 reports `8f0096bc` on their Ioniq 5 |
| `liblinux-head-unit.so` | `11048155…` | rastalr base `110481…` "matches our car" (Ioniq 5); **this car's TBT shim logged `fingerprint OK /app/lib/liblinux-head-unit.so`** |
| `libreceiver-lib.so` | `124796e1…` | **this car's EV shim logged `landmarks VALIDATED libreceiver-lib…`** |
| `vbtd-51` | `55e21d07…` | Fidel10 reports stock `55e21d07` on their Ioniq 5 |

So the AA stack is byte-identical Inster↔Ioniq 5 at `260128`; the injector gate should pass on this car. The car
has the Wi-Fi chip (`WIFI_HW=1`, PCI `14e4:43ef`). Being RAM-only, it **coexists with the TBT/EV shims** (they all
inject into `AppProjection`; the on-car logs already show them loading together).

## Status, risks, and the field-fix playbook
NDG's module is **"🧪 in progress: the phone joins the hotspot; the hand-over to projection is not finished."** The
mechanism and both build stages exist and the `:5288` self-test is implemented, but a reliable end-to-end phone
session is not confirmed, and it was developed on the Inster, not driven on a 3D-High car.

Fidel10 hardened the *same transport* (BT SPP/WPP + wpa_supplicant AP) over 2026-12-11→16. These field fixes are
architecture-independent and map onto NDG's full mode (ported in the companion commit, **untested on car**):
- **Cold-boot BT patchram race:** `vbtd` uploads `bt_patchram.hcd` over `/dev/ttyS0` (~10–25 s) before registering
  its D-Bus adapter, so a one-shot `ListenSPP` at T+4 s fails (`ServiceUnknown`) or is wiped. Fix: **poll** until
  `setConnectableAttribute(true)` succeeds before `ListenSPP`, plus a **keepalive** that re-asserts
  `ListenSPP`/connectable at T+15 s/T+30 s and on `vbtd` PID change.
- **Mid-session SPP guard:** while a TCP AA session is `ESTABLISHED`, a new SPP open / WPP frame makes the bridge
  re-send `WifiStart`, which tears down and reconnects the live session. Fix: **ignore SPP opens / WPP while the
  TCP session is established**, and skip the `ListenSPP` keepalive during an established session.
- **Firewall:** stock `INPUT` is `DROP`; the AP subnet must be allowed to the AA port. NDG already allows
  `10.10.0.0/24 → tcp/5288`; just confirm it is inserted before the drop.
- **Restart scope:** never a full `ApplicationLauncher` restart (it has blacked the 360 camera on cars that have
  one); an `AppProjection`-only restart (app ID 110) is the safe path. NDG already uses `restart-projection.sh`.
- **Session drop = ping timeout:** the AA stack closes on `handlePingNotResponse()` after 3000 ms. Fidel10 adds a
  delayed (≈15 s) transport reset instead of an immediate one, so the phone's normal ~5 s reconnect is not cut off.

## Recommended path (starts safe)
1. **Self-test first:** `NDG_AA_MODE=selftest` (the hidden "Wireless AA: native receiver self-test" hub row, or run
   `wireless.sh` by hand). Injects the receiver, checks `:5288` opens on `127.0.0.1`, **no Wi-Fi change, no phone**,
   ~1 min, RAM-only. Confirms the **receiver core** (inject → landmarks → factory `TcpServer` binds `:5288`) on this
   car. **It does _not_ exercise the SPP hardening:** selftest is S0–S3b and returns at `finish 0` (`wireless.sh`
   ~line 216) *before* `register_spp` (~line 302) and the S9 keepalive, which live in the full-mode path only. A
   passing self-test says nothing about the cold-boot `ListenSPP` poll or the keepalive.
2. **Full mode** = the only mode that runs the SPP hardening: `AA_WIRELESS_AUTO=1` (or the "77" hub row), car parked,
   phone BT-paired first; it then joins the NDG hotspot. This is where S6/S7 (native start + vbtd arm), `register_spp`
   (S8 cold-boot poll) and the S9 keepalive run — watch the session's `aa-wireless-*` dir for `native.log`/`vbtd.log`
   and the `S6`/`S7`/`S8`/`S9` marks. **Both the cold-boot race fix and the keepalive are still UNTESTED on car.**
3. **If full mode is flaky:** apply the field fixes above (companion commit) and consult Fidel10 `docs/12`/`16`.

## References
- NDG: `modules/android-auto/wireless.sh`, `bin/ndg_aa_native.so`, `bin/ndg_vbtd_bridge.so`,
  `evidence/aa-native-receiver-stage1.md`, `evidence/vbtd-aa-spp-gate.md`, `features/aa-wireless/README.md`.
- Fidel10/ioniq5-gen5w-car-tweaks: `docs/12-aa-wireless-findings.md`, `docs/16-aa-working-2026-12-11.md`,
  `scripts/ap-up.sh`, `scripts/aa/aa_relay.c`, `scripts/aa/aa_spp_bridge_ap.c`, `scripts/aa/aa-on.sh`.
- rastalr/gen5w-wireless-aa (AGPL-3.0, same platform); MurzzZ/gen5w_l-s5w_l; LocalPaperAI/ioniq6-carplay;
  nickles-lee/hkg_SCOURGE.
