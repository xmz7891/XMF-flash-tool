pragma Singleton
import QtQuick

// XMF desktop theme — "industrial amber" direction:
// warm paper/graphite surfaces, amber accent, dark section header bars,
// 4–12px radii, 10–14px type scale, denser rows. Light and dark variants.
QtObject {
    id: theme

    property bool darkMode: false

    // ---- motion -----------------------------------------------------------
    property bool animations: true
    // Window-aware type scale: 1.0 at the 1180x760 reference size, shrinks
    // (never grows) for smaller windows so labels keep their breathing room.
    property real uiScale: 1.0
    function fs(size) { return Math.max(10, Math.round(size * uiScale)) }
    readonly property int durFast: animations ? 110 : 0
    readonly property int durNormal: animations ? 180 : 0
    readonly property int durSlow: animations ? 260 : 0
    readonly property int easing: Easing.OutCubic
    readonly property int spring: Easing.OutCubic

    // ---- window / surfaces -------------------------------------------------
    readonly property color windowBg: darkMode ? "#171614" : "#E8E5DE"
    readonly property color windowTint: darkMode ? "#FF171614" : "#FFE9E4DA"
    readonly property color windowBorder: darkMode ? "#3E382F" : "#C9C3B7"

    readonly property color panel: darkMode ? "#1F1E1B" : "#FAF9F6"
    readonly property color panelAlt: darkMode ? "#262521" : "#F1EFEA"
    readonly property color panelHover: darkMode ? "#31302B" : "#F5EBDD"
    readonly property color toolbar: darkMode ? "#24231F" : "#F4F2ED"
    readonly property color sidebar: darkMode ? "#1C1B18" : "#F0EEE9"

    readonly property color border: darkMode ? "#373530" : "#D5D0C6"
    readonly property color borderStrong: darkMode ? "#4A463E" : "#C0B9AA"
    readonly property color divider: darkMode ? "#31302B" : "#E0DCD2"

    // ---- dark section header bars -----------------------------------------
    readonly property color sectionBg: darkMode ? "#25241F" : "#272622"
    readonly property color sectionText: "#F3F0E9"
    readonly property color sectionMuted: darkMode ? "#C2BCB0" : "#B8B1A4"

    // ---- text --------------------------------------------------------------
    readonly property color text: darkMode ? "#EDE8DE" : "#23211D"
    readonly property color textSub: darkMode ? "#C2BCB0" : "#5A554B"
    readonly property color textMuted: darkMode ? "#8F8A80" : "#827C71"
    readonly property color textOnAccent: "#FFFFFF"

    // ---- accent (industrial amber; primary actions only) -------------------
    readonly property color accent: darkMode ? "#D9A13D" : "#B96A0A"
    readonly property color accentHover: darkMode ? "#E8B45A" : "#9A5208"
    readonly property color accentSoft: darkMode ? "#33291A" : "#F8EFDF"
    readonly property color selection: darkMode ? "#3A2F1F" : "#F0E2CC"

    // ---- status ------------------------------------------------------------
    readonly property color success: darkMode ? "#7FA650" : "#3F743B"
    readonly property color warning: darkMode ? "#D99A55" : "#B44312"
    readonly property color danger: darkMode ? "#D46A63" : "#A62A23"

    // ---- legacy aliases ----------------------------------------------------
    readonly property color accent2: darkMode ? "#31302B" : "#E4DDD0"
    readonly property color bg0: windowBg
    readonly property color bg1: panel
    readonly property color glass: panel
    readonly property color glassHover: panelHover
    readonly property color glassStrong: panelAlt
    readonly property color glassHighlight: darkMode ? "#14FFFFFF" : "#FFF9EF"
    readonly property color borderAccent: accent
    readonly property color qcom: darkMode ? "#D9A13D" : "#9A5208"
    readonly property color mtk: darkMode ? "#C2BCB0" : "#5A554B"
    readonly property color sprd: darkMode ? "#C2BCB0" : "#655F54"
    readonly property color rk: darkMode ? "#D9A13D" : "#9A5208"
    readonly property color aw: darkMode ? "#C2BCB0" : "#5A554B"

    // ---- geometry ----------------------------------------------------------
    readonly property int r22: 6
    readonly property int r20: 6
    readonly property int r18: 4
    readonly property int r16: 4
    readonly property int r14: 4
    readonly property int r12: 4
    readonly property int r10: 3
    readonly property int r8: 3
    readonly property int r6: 3
    readonly property int pill: 999
    readonly property int pagePadding: 16
    // spacing scale (4px base)
    readonly property int s2: 2
    readonly property int s4: 4
    readonly property int s6: 6
    readonly property int s8: 8
    readonly property int s12: 12
    readonly property int s16: 16
    readonly property int s20: 20
    readonly property int s24: 24

    readonly property string fontFamily: "Microsoft YaHei UI"

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function lighten(c, amount) {
        return Qt.rgba(Math.min(1, c.r + amount), Math.min(1, c.g + amount), Math.min(1, c.b + amount), c.a);
    }

    function platformColor(id) {
        switch (id) {
        case "qcom": return qcom
        case "mtk": return mtk
        case "sprd": return sprd
        case "rk": return rk
        case "aw": return aw
        }
        return textSub
    }

    function fadeGradient(c) {
        return [ { position: 0.0, color: alpha(c, 0.10) }, { position: 1.0, color: alpha(c, 0.0) } ];
    }
}
