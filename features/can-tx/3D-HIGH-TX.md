# 3D-High (Ioniq 5 / Ioniq 6 / EV6) transmit: the theory behind it

**Status: THEORY. Never sent from NDG on any car.** Built from static RE of the head unit's own navigation app (AppNavi,
fw 260128, same image on every Gen5W car) plus the public Ioniq 5 work of Fidel10 / WiCAN. On a 3D-High car NDG sends these
only with **two** opt-ins: `TRY_UNTESTED=1` and `TRY_3D_CAN=1` (hub: "Allow theory"). Every frame is logged to the stick
with a `3D-THEORY` line.

## Where the split is
AppNavi reads `SystemVariantData.canDBGen` and branches at **`< 2`** (2D and 3D-Low: the "classic" messages, the ones the
Inster uses) versus **`>= 2`** (3D-High and 3D-High-ext). So:

- **3D-Low cars use exactly the Inster's messages.** NDG treats them like another 2D car: one opt-in (`TRY_UNTESTED=1`).
- **3D-High cars get the same content under other IDs, with swapped byte / nibble order.**

`CANService` builds the Inster frame as always, checks it with the same payload rules, interlocks and rate limits, and
only then translates it (`to3g()` in `tooling/modules/can-tx/ndg_cantx.c`).

## The mapping (classic → 3D-High), from the decompiled senders

| Content | Inster / classic | 3D-High | Transformation | Source (AppNavi, file address) |
|---|---|---|---|---|
| Turn arrow, distance, bar | 0x115 | **0x4CC** | distance u16 little-endian (`d4↔d5`); km: `d3=0xFF`, unit in low nibble (`SWN(d6)`), tenths in high nibble (`SWN(d7)`); far metres: `d3=0xFF`, `d6=0xF0`, `d7=0x00`; near metres (`0x0D`/`0x1F`/`0x19`): `d6=d7=0x00`; idle/no-turn (`0x08`/`0x02`): `d7=0x00` | `sendClusterTurnData_3GEN_Linux` 0x223a560 + car-verified on IONIQ 5/6 |
| Lane-point distance, road event, bar | 0x123 | **0x640** | u16 fields little-endian (d0↔d1, d4↔d5), nibbles of d2 and d6 swapped, d3: 2-bit field to bits 0-1, 4-bit field to bits 4-7 | `sendClusterPatternDist_Linux` 0x2243cc0 (both branches) |
| Destination distance / ETA | 0x1E7 | **0x4E8** | d0 nibbles swapped, distance little-endian, d6 bit fields mirrored (2+2+4 → 4+2+2) | `sendClusterSubInfoData_Linux` 0x226fa80 (both branches) |
| Street / destination text (ISO-TP) | TP 0x49B | **TP 0x6E7** | same payload | `clusterInfoSendOnTimer` 0x2231b00 |
| Charger on route (preconditioning) | 0x227 | **0x0C7** | status from d3 b0-2 to d3 b5-7, connector from d4 b5-7 to d4 b0-2 | `sendHU_EV_Msg_Linux` 0x2234e00 (`features/power-charts/PRECONDITIONING.md` §3.1) |
| km / min to the charger | 0x558 | **0x4ED** | Motorola → Intel packing of the 11-bit km and 10-bit min | `sendHU_GW_07_Msg_Linux` 0x2235470 (§3.2) |

Independent checks:
- The 0x4E8 layout we derive (tenths<<4 | unit, distance little-endian, flag in d6 b0-3) is exactly Fidel10's WiCAN
  "cluster distance/flag" layout for the Ioniq 5.
- 0x227 status 2 / ultra-fast becomes `0x0C7 FF 00 00 40 03 …`: Fidel10's / WiCAN's START frame (apart from d0), and the
  invalid value `E0 07` is their IDLE frame.
- The worked examples in PRECONDITIONING.md (`0x558 … 03 20 90` = 25 km / 18 min → `0x4ED … 19 90 00`) come out of
  `to3g()` unchanged (host test `test_cantx.sh`).

## Windshield HUD (THEORY, never confirmed on an Ioniq 5)
The frames above drive the **cluster**. The **windshield HUD** is separate: it ignores the cluster's 0x4CC arrow and
shows nothing unless it also receives a turn distance on **0x63E** and an **F2 maneuver list** on the text ISO-TP id.
This is Fidel10's root-cause on a 2021 Ioniq 5 (their first demo lit the cluster — destination name, checkered flag, ETA —
but the HUD stayed blank until 0x63E + F2 were added) and the layouts in JacobPantuso/numen-docs (decoded on an Ioniq 6).

`nav-follow` now sends these on a 3D-High car when `AA_TBT_HUD=1` (default on; needs both opt-ins), right after each
maneuver, on top of the cluster frames:

| What | ID | Layout (our encoder) | Source |
|---|---|---|---|
| HUD turn distance | **0x63E** | `[tenths<<4\|unit, 00, this-turn m LE, next-turn m LE (0=unknown), 00, 00]` | numen-docs (HUD reads distance here **only**); Fidel10 `hud_demo.c` |
| HUD maneuver list | **TP 0x6E7** | `F2 00 00` (blank), then ≥310 ms later `F2 01 <code> 00 00 <UTF-16LE street> 00 00 00` | numen-docs §F2; code map in `MAN_HUD[]` (right 0x43, left 0x46, sharp 0x44/0x45, slight 0x42/0x47, U-turn 0x48, fork 0x92, roundabout 0x60+exit) |

Caveats (all logged as THEORY):
- numen-docs is an **Ioniq 6** decode and explicitly warns the Ioniq 5 differs; it even puts the F2 list on **0x6DF**, while
  Fidel10's Ioniq 5 demo used **0x6E7** (our text id), which is what we reuse. Confirm against a recording of the car's own
  built-in navigation (`CAN_RECORD=1`).
- The F2 street is written as UTF-16LE from a Latin-1 fast path (fine for ASCII road names).
- Gated exactly like the other 3D-High TX: car3d (`CARFAM 3DH` + `TRY_UNTESTED=1` + `TRY_3D_CAN=1`); `build_cantx.sh`
  asserts 0x63E is refused on any non-3D-High car. The only new D-Bus surface is 0x63E via the existing
  `SetCANMicomRecv` and the F2 payload via the existing `SetCANTPMicomRecv` (0x6E7) call sites.

## What is not covered
- **Lane guidance** (3D-High TP 0x680/0x681, F1) is not built for any car yet — the HUD shows the turn without it.
- **The parked check** of the CAN TX test page reads the Inster's speed / brake / EPB messages, which a 3D-High car may
  not carry, so the hand tests can refuse there. The Maps follower and the preconditioning timer do not use it.
- **Receive side (feedback)**: 3D-High decodes come from the vendor's own 3D-High decoder (`ndg_canrx`, tag `3DH:`):
  SoC, power, climate, heater, range, odometer, charging, speed, and (theory) battery conditioning mode
  0x25D d5>>6 and indicator 0x2AD d1 b4-5. None of them has been seen on a real 3D-High car by us.
