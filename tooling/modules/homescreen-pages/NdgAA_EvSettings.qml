// Android Auto page card (slot "aa", near the bottom): the Battery page's power source (stick setting BAT_PSRC: 0 auto =
// battery pack, else the motor with a "motor only" label; 1 pack; 2 motor). The battery size for Google Maps
// (AA_EV_CAP_WH) lives in the EV range card (NdgAA_EvModel.qml), collapsed when the car reports its own size.
import QtQuick 2.3

Item {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 400
    height: 136
    property int capSet: (cc.pg && cc.pg.set && cc.pg.set.AA_EV_CAP_WH !== undefined) ? cc.pg.set.AA_EV_CAP_WH : 0
    property int psrcSet: (cc.pg && cc.pg.set && cc.pg.set.BAT_PSRC !== undefined) ? cc.pg.set.BAT_PSRC : 0
    property int logWh: 0                   // the shim's last "capacity N Wh (...)"
    property string logSrc: ""
    property string logVar: ""              // the shim's last "variant: <name> [...] (...)", name only ("none" = no band fits)
    property bool inster: !(cc.hub && cc.hub.sup && cc.hub.sup.class && cc.hub.sup.class !== "inster")
    function refresh() {
        if (!cc.pg) return
        cc.pg.readFile("/tmp/ev_aa_model.log", function(t) {
            var m = t.match(/capacity \d+ Wh \(([^)]*)\)/g)
            if (!m) { cc.logWh = 0; cc.logSrc = ""; return }
            var lm = m[m.length - 1]; cc.logWh = parseInt(lm.replace(/^capacity /, ""), 10) || 0
            cc.logSrc = lm.replace(/^capacity \d+ Wh \(/, "").replace(/\)$/, "")
            var vi = t.lastIndexOf("variant: "); cc.logVar = vi < 0 ? "" : t.substring(vi + 9, t.indexOf("\n", vi) < 0 ? t.length : t.indexOf("\n", vi)).replace(/ \[.*$/, "").replace(/^none \(.*$/, "none")
        })
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: cc.refresh() }
    function srcText(s) {
        return s === "EV_AA_CAPACITY_WH" ? "your setting" : s === "car BMS via CAN" ? "the car's battery management (CAN)"
             : s === "cars.json" ? "NDG car data (cars.json)" : s === "fallback estimate" ? "fallback estimate (no data for this car)" : s
    }
    property real bmsWh: cc.hub ? cc.hub.num("CAPWH") : NaN
    // what the Maps model uses: the shim's log while it runs (and the setting has not just changed), else the same order it uses
    property bool logCurrent: cc.logWh > 0 && (cc.capSet > 0 ? cc.logSrc === "EV_AA_CAPACITY_WH" && cc.logWh === cc.capSet : cc.logSrc !== "EV_AA_CAPACITY_WH")
    property int useWh: cc.logCurrent ? cc.logWh : (cc.capSet > 0 ? cc.capSet : (!isNaN(cc.bmsWh) ? Math.round(cc.bmsWh) : (cc.inster ? 49000 : 0)))
    property string useSrc: cc.logCurrent ? cc.srcText(cc.logSrc)
                          : (cc.capSet > 0 ? "your setting" : (!isNaN(cc.bmsWh) ? "the car's battery management (CAN)"
                          : (cc.inster ? "NDG car data (cars.json)" : "car data or fallback, picked when the model loads")))
    function kwh(wh) { return wh > 0 ? (Math.round(wh / 100) / 10).toFixed(1).replace(/\.0$/, "") : "--" }
    property var caps: [0, 39200, 42000, 49000, 58000, 64000, 74000, 77400, 84000]

    NdgCard {
        width: cc.width; height: cc.height; title: "Battery page power"; note: "what the Battery page gauge shows"
        help: "The gauge on the Battery page. Auto shows the battery pack (voltage × current) and, on a car where NDG cannot read the pack, the motor power with a 'motor only' label (climate, 12 V and heater draw are then missing). Battery = the pack only ('--' when the car gives none). Motor = always the motor. (The battery size for Google Maps is in the EV range card above.)"
        Row { x: 0; y: 0; spacing: 8
            Repeater { model: [ { v: 0, t: "Auto" }, { v: 1, t: "Battery pack" }, { v: 2, t: "Motor" } ]
                Rectangle { width: ((cc.width - 36) - 16) / 3; height: 42; radius: 12
                    color: cc.pg ? cc.pg.chip(cc.psrcSet === modelData.v) : "#2B2D33"; border.color: cc.psrcSet === modelData.v ? "#4CAF62" : "#43464D"
                    Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_R"; font.pixelSize: 18; text: modelData.t }
                    MouseArea { anchors.fill: parent; onClicked: if (cc.pg) cc.pg.pick("BAT_PSRC", modelData.v) } } } }
        Text { x: 0; y: 50; width: parent.width; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14
               text: cc.psrcSet === 1 ? "pack voltage × current only; '--' on a car where NDG cannot read them"
                   : cc.psrcSet === 2 ? "motor power (drive / regen) only"
                   : "battery pack if the car gives it, else the motor (labelled 'motor only')" }
    }
}
