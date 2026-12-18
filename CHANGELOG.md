# Changelog

Releases are git tags `vYYYY.MM.DD` (a second release on one day: `vYYYY.MM.DD.2`). A build shows its version on the
hub's Info page and in `session.log`: the tag, plus the commits since it and the commit hash when it is not a release
(`v2026.12.12-59-ge1f99d0`), plus `-dirty` when it was built from uncommitted changes. How to cut a release:
[`tooling/builds/README.md`](tooling/builds/README.md).

## Unreleased (since v2026.12.12)

### New

- **Wireless CarPlay** (off by default, untested on a car): the `iap2bt` bridge is built from addioCable's iap2-bridge
  on LIVI. It shares the Android Auto hotspot and Bluetooth bridge, so both can be enabled and the phone that connects
  wins. The `libcpaac` audio shim gives CarPlay audio and Now Playing. It is mounted at plug, before the projection app
  starts, so no restart is needed. Starting CarPlay from the hub after Android Auto loaded restarts phone projection
  once and re-arms Android Auto.
- **Wireless Android Auto fast start** (`AA_FAST_START`, on): the helper is injected as soon as the projection app is
  stable, not after a fixed wait. The navigation and EV shims are armed before the phone is invited, and a ListenSPP
  keepalive keeps the phone's Bluetooth invitation registered.
- **One hotspot for Android Auto and CarPlay**: named after the car, with channel and hidden-name settings. A guard
  re-adds the address and restarts the DHCP server if either goes away (Oldcustard).
- **Preconditioning page** (DRIVE): shows preconditioning started by Maps or by the car's own navigation, and can stop
  it for this route.
- **Cluster turn-by-turn**:
  - lane guidance, a far-turn hold, the arrival icon and stops in the turn list;
  - the factory navigation's own byte layout;
  - on 3D-High cars, route state, lanes, TBT cards and destination matched to an IONIQ 6's own frames (Oldcustard);
  - `navi_mute` silences the car's own navigation on the cluster while Android Auto guides (`AA_NAVI_MUTE`).
- **Developer Wi-Fi tools** (Wi-Fi / SSH page, Switch tab; need developer tools): switch between the projection
  hotspot and home Wi-Fi + SSH, a second Wi-Fi link (`WIFI_DUAL`, off) and a DLT dump of the cluster / HUD navigation
  messages (Oldcustard).
- **3D-High cluster options** (beckershoff): `AA_TBT_FORCE_CLASSIC` sends the classic cluster messages instead of the
  translated ones, and `AA_TBT_FAR3D` uses the far-turn distance layout seen on an Ioniq 5 (off: it contradicts the
  IONIQ 6 capture).
- **N Sound on E-GMP cars** (beckershoff): reacts to the gear selector and uses drive power as the load;
  `NSOUND_PIPE_MS` adds a buffer if the sound stutters.
- **Navigation priority** (`AA_NAV_FOCUS`): chooses which navigation wins when both the car's and Android Auto's guide.
- **Profile** (untested): Driver Attention Warning and speed-limit warning, applied on command.
- **System log capture** for bug reports (`SYSLOG_CAPTURE`). Logs scrub MACs, network and phone names and serials
  unless `LOG_RAW=1`.
- **N Sound**: volume, headroom, punch (loudness shaping), a quieter cruise, an I5 turbo, crackle volume, buffer and
  priority settings, and an option to silence Sounds of Nature while it plays.
- **Battery page** power source setting (`BAT_PSRC`). Maps EV model: a battery size setting (`AA_EV_CAP_WH`) and a
  3D-High state-of-charge source.
- **Kia Ceed SW (MY20)**: detection and the `cd` build, which has Android Auto wireless on by default (gschuurman).
- **Firmware**: 260319 (IONIQ 6) accepted with the same hook landmarks. 240710 (Ioniq 5, Australia) is in the "try"
  tier after an owner's tests.
- **Licences** on every stick (`LICENSES/`), with credits and contributors in the README.
- **Versions**: builds carry a git release string (tag, commits since, hash, `-dirty`) and their build time.

### Changed

- Hub reorganised: Projection settings (navigation priority, SSH), Battery page power moved to NDG Settings, and the
  untested features flag (`untested` in MODULES.conf).
- 3D-High CAN transmit is still behind two opt-ins, but owners have now tried it: cluster turn-by-turn on an IONIQ 6,
  and cluster turn-by-turn and preconditioning on an EV6.
- Every shipped binary builds from source again. CANService, the CAN decoder, the EV model, N Sound, the Android Auto
  helpers and the vbtd bridge were recovered from binaries after a data loss.

### Fixed

- Settings toggles took 9–25 s to apply, and a switch could flip back meanwhile. They now apply in about a second.
- EV model refused on the car because busybox 1.23's awk read `T (` as a function call. The build now lints shipped
  awk for the car's parser.
- HU CAN-TX and audio taps lagged up to about 35 s (a byte-at-a-time read loop).
- Lanes: the stray "30 m" strips and strips on long straights came from the car's own navigation. They no longer show
  while Android Auto guides.
- Battery page power line stayed violet after regen.
- CAN decoder: the 22 settings-echo decodes are back.
- Plug-lock race on start-up (beckershoff); a launcher that re-runs the payload while the stick is in no longer
  restarts the session when the stick's USB id can't be read (beckershoff).
- Android Auto and CarPlay no longer fight over the Bluetooth bridge. CarPlay keeps its logs when the car is switched
  off.

### Thanks

Oldcustard (IONIQ 6 / fw 260319: 3D-High cluster frames, lanes, TBT cards, `navi_mute`, the shim gate, the hotspot and
DHCP guards, the Wi-Fi switch and DLT dump), beckershoff (plug-lock race fix, Android Auto wireless hardening, IONIQ 5 3D-High CAN, E-GMP N Sound, classic cluster
messages), gschuurman (Kia
Ceed), ultragain (EV6 tests and live preconditioning findings, #4), cheesedasher and Sobuno (fw 240710 and usb2root
reports, #3), LocalPaperAI / addioCable (the CarPlay bridge this builds on).
