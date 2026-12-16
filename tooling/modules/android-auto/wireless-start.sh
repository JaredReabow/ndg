#!/bin/sh
# MENU-TITLE: Wireless Android Auto (native, phone)
# MENU-DESC: Parked, phone BT-paired (for EV range in Maps tap 85 FIRST). Hotspot + factory AA server; phone connects itself. Unplug = stop.
# Thin wrapper: runs 76 in full mode (AP + firewall + native session + vbtd SPP bridge + ListenSPP).
#
# WIFI_DUAL=1 (off by default): keep the home-network link alongside the hotspot (concurrent AP+STA, works on the
# IONIQ 6: wlan0 = AP, wlan1 = client of the home network, two channels), so SSH over home Wi-Fi keeps working while
# Android Auto runs. Off by default because the client's channel switches dropped Android Auto on the drive
# (2026-12-15). The supervisor exits with the hotspot.
_d=$(dirname "$0")
if [ "$(sed -n 's/^WIFI_DUAL=//p' /tmp/.ndg_settings.conf 2>/dev/null | head -n 1)" = 1 ]; then
    ( sh "$_d/wifi-dual.sh" watch ) </dev/null >/dev/null 2>&1 &
fi
exec env NDG_AA_MODE=full sh "$_d/wireless.sh" "$@"
