import QtQuick 2.9
import QtQuick.Window 2.2
import QtQuick.LocalStorage 2.0
import "licz.js" as L

// Kalkulator - MikroAplikacje, wersja na tablet Startax (liczy tym samym licz.js co wersja na komputer).
Window {
    id: win
    visible: true
    width: 1200; height: 1920
    color: "#06231a"
    title: "Kalkulator"
    readonly property real u: Math.min(width, height) / 1200
    readonly property color mint: "#7ff5c8"
    readonly property color dim: "#8fbfa9"
    readonly property color line: "#1d5440"

    property string expr: ""
    property string upper: ""
    property bool justDone: false
    property string result: "0"
    property bool err: false
    property var hist: []

    function db() { return LocalStorage.openDatabaseSync("MikroKalkulator", "1.0", "Kalkulator", 200000) }
    Component.onCompleted: {
        db().transaction(function(tx) {
            tx.executeSql("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)")
            var r = tx.executeSql("SELECT v FROM kv WHERE k = 'hist'")
            try { hist = r.rows.length ? JSON.parse(r.rows.item(0).v) : [] } catch (e) { hist = [] }
        })
    }
    function saveHist() {
        var s = JSON.stringify(hist)
        db().transaction(function(tx) { tx.executeSql("INSERT OR REPLACE INTO kv VALUES ('hist', ?)", [s]) })
    }
    function preview() {
        err = false
        upper = expr
        if (!expr) { result = "0"; return }
        try { result = L.format(L.evaluate(expr)) } catch (e) { result = "..." }
    }
    function press(k) {
        if (k === "C") { expr = ""; justDone = false; return preview() }
        if (k === "←") { expr = expr.slice(0, -1); justDone = false; return preview() }
        if (k === "=") return done()
        if (k === "±") {
            var m = expr.match(/(.*?)(−?)([0-9,]+%?)$/)
            if (m) expr = m[1] + (m[2] ? "" : "−") + m[3]
            return preview()
        }
        if (justDone && /[0-9,(√]/.test(k)) expr = ""
        justDone = false
        expr += k
        preview()
    }
    function done() {
        if (!expr) return
        try {
            var out = L.format(L.evaluate(expr))
            var h = hist.slice(); h.unshift({ e: expr, r: out }); hist = h.slice(0, 50)
            saveHist()
            upper = expr + " ="
            result = out
            expr = out.replace(/\s/g, "").replace(/^-/, "−")
            justDone = true
        } catch (e) { result = String(e); err = true }
    }

    Rectangle {
        id: top
        width: parent.width; height: 150 * u; color: "#04190f"
        Text { x: 50 * u; anchors.verticalCenter: parent.verticalCenter; text: "Kalkulator"; color: win.mint; font.pixelSize: 64 * u; font.bold: true; font.family: "Ubuntu" }
        Btn { anchors.right: parent.right; anchors.rightMargin: 40 * u; anchors.verticalCenter: parent.verticalCenter; label: histBox.visible ? "Zamknij historie" : "Historia"; onClicked: histBox.visible = !histBox.visible }
        Line3 { anchors.bottom: parent.bottom }
    }
    Rectangle {
        id: screen
        anchors.top: top.bottom; anchors.topMargin: 40 * u; x: 40 * u; width: parent.width - 80 * u; height: 380 * u
        radius: 30 * u; color: "#0a2e22"; border.color: win.line; border.width: 3 * u
        Text {
            id: shown
            anchors.right: parent.right; anchors.rightMargin: 40 * u; y: 50 * u; width: parent.width - 80 * u
            horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft
            text: win.upper
            color: win.dim; font.pixelSize: 50 * u; font.family: "Ubuntu"
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 40 * u; anchors.bottom: parent.bottom; anchors.bottomMargin: 50 * u
            width: parent.width - 80 * u; horizontalAlignment: Text.AlignRight
            text: win.result; elide: Text.ElideLeft
            color: win.err ? "#ff5a5a" : win.mint; font.bold: true; font.family: "Ubuntu"
            font.pixelSize: win.err ? 50 * u : (win.result.length > 12 ? 90 * u : 130 * u)
        }
    }
    Grid {
        id: keys
        anchors.top: screen.bottom; anchors.topMargin: 40 * u; anchors.bottom: parent.bottom; anchors.bottomMargin: 40 * u
        x: 40 * u; width: parent.width - 80 * u
        columns: 5; spacing: 18 * u
        readonly property real kw: (width - spacing * 4) / 5
        readonly property real kh: (height - spacing * 4) / 5
        Repeater {
            model: [["C", "c"], ["(", "fn"], [")", "fn"], ["%", "fn"], ["←", "c"],
                    ["7", ""], ["8", ""], ["9", ""], ["÷", "op"], ["√", "op"],
                    ["4", ""], ["5", ""], ["6", ""], ["×", "op"], ["^", "op"],
                    ["1", ""], ["2", ""], ["3", ""], ["−", "op"], ["±", "fn"],
                    ["0", ""], [",", ""], ["00", ""], ["+", "op"], ["=", "eq"]]
            Rectangle {
                width: keys.kw; height: keys.kh; radius: 30 * u
                color: ma.pressed ? "#1d5440" : (modelData[1] === "eq" ? "#3ddc84" : "#0e3828")
                border.color: win.line; border.width: 3 * u
                scale: ma.pressed ? 0.95 : 1
                Behavior on scale { NumberAnimation { duration: 70 } }
                Text {
                    anchors.centerIn: parent; text: modelData[0]; font.family: "Ubuntu"; font.pixelSize: 64 * u
                    font.bold: modelData[1] === "eq"
                    color: modelData[1] === "eq" ? "#04150e" : modelData[1] === "op" ? win.mint : modelData[1] === "c" ? "#ff5a5a" : modelData[1] === "fn" ? win.dim : "#e8fff6"
                }
                MouseArea { id: ma; anchors.fill: parent; onClicked: win.press(modelData[0]) }
            }
        }
    }
    Rectangle {
        id: histBox
        anchors.top: top.bottom; anchors.bottom: parent.bottom; width: parent.width
        color: "#06231a"; visible: false
        MouseArea { anchors.fill: parent }
        ListView {
            id: hl
            anchors.fill: parent; anchors.margins: 40 * u; anchors.bottomMargin: 170 * u; clip: true; spacing: 12 * u
            model: win.hist
            delegate: Rectangle {
                width: hl.width; height: 150 * u; radius: 22 * u; color: "#0e3828"; border.color: win.line; border.width: 2 * u
                Text { anchors.right: parent.right; anchors.rightMargin: 36 * u; y: 22 * u; width: parent.width - 72 * u; horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft; text: modelData.e + " ="; color: win.dim; font.pixelSize: 32 * u; font.family: "Ubuntu" }
                Text { anchors.right: parent.right; anchors.rightMargin: 36 * u; anchors.bottom: parent.bottom; anchors.bottomMargin: 20 * u; text: modelData.r; color: win.mint; font.pixelSize: 50 * u; font.bold: true; font.family: "Ubuntu" }
                MouseArea { anchors.fill: parent; onClicked: { win.expr = modelData.r.replace(/\s/g, "").replace(/^-/, "−"); win.justDone = true; win.preview(); histBox.visible = false } }
            }
            Text { anchors.centerIn: parent; visible: hl.count === 0; text: "Tu pojawia sie wyniki"; color: win.dim; font.pixelSize: 36 * u; font.family: "Ubuntu" }
        }
        Btn { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 40 * u; label: "Wyczysc historie"; danger: true; onClicked: { win.hist = []; win.saveHist() } }
    }
}
