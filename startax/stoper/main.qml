import QtQuick 2.9
import QtQuick.Window 2.2

// Stoper i minutnik - MikroAplikacje, wersja na tablet Startax. Gdy minutnik skonczy, ekran miga na czerwono.
Window {
    id: win
    visible: true
    width: 1200; height: 1920
    color: ringing && flash ? "#5a1414" : "#06231a"
    title: "Stoper i minutnik"
    readonly property real u: Math.min(width, height) / 1200
    readonly property color mint: "#7ff5c8"
    readonly property color green: "#3ddc84"
    readonly property color red: "#ff5a5a"
    readonly property color dim: "#8fbfa9"
    property int tab: 0

    function pad(n) { return ("0" + n).slice(-2) }
    function fmt(ms, cs) {
        var t = Math.max(0, ms)
        var h = Math.floor(t / 3600000), m = Math.floor(t / 60000) % 60, s = Math.floor(t / 1000) % 60
        var head = (h ? h + ":" + pad(m) : pad(m)) + ":" + pad(s)
        return cs ? head + "," + pad(Math.floor(t / 10) % 100) : head
    }

    // ---- stoper ----
    property real swStart: 0
    property real swAcc: 0
    property bool swRun: false
    property var laps: []
    property real lastLap: 0
    property real nowMs: 0
    function swNow() { return swAcc + (swRun ? nowMs - swStart : 0) }

    // ---- minutnik ----
    property int tmSet: 300
    property real tmLeft: 300000
    property real tmEnd: 0
    property bool tmRun: false
    property bool ringing: false
    property bool flash: false
    function setTo(s) { if (tmRun || ringing) return; tmSet = Math.max(5, Math.min(99 * 60 + 55, s)); tmLeft = tmSet * 1000 }
    function stopRing() { ringing = false; tmLeft = tmSet * 1000 }

    Timer {
        interval: 33; repeat: true; running: true
        onTriggered: {
            nowMs = Date.now()
            if (tmRun) {
                tmLeft = tmEnd - nowMs
                if (tmLeft <= 0) { tmLeft = 0; tmRun = false; ringing = true }
            }
        }
    }
    Timer { interval: 400; repeat: true; running: win.ringing; onTriggered: win.flash = !win.flash }

    Rectangle {
        id: top
        width: parent.width; height: 150 * u; color: "#04190f"
        Text { x: 50 * u; anchors.verticalCenter: parent.verticalCenter; text: "Stoper <font color='#ff5a5a'>i minutnik</font>"; textFormat: Text.StyledText; color: win.mint; font.pixelSize: 56 * u; font.bold: true; font.family: "Ubuntu" }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 30 * u; anchors.verticalCenter: parent.verticalCenter; spacing: 14 * u
            Btn { label: "Stoper"; primary: win.tab === 0; onClicked: win.tab = 0 }
            Btn { label: "Minutnik"; primary: win.tab === 1; onClicked: win.tab = 1 }
        }
        Line3 { anchors.bottom: parent.bottom }
    }

    // ---------- STOPER ----------
    Item {
        anchors.top: top.bottom; anchors.bottom: parent.bottom; width: parent.width
        visible: win.tab === 0
        Text {
            id: swT
            anchors.horizontalCenter: parent.horizontalCenter; y: 120 * u
            text: { var s = fmt(swNow(), true); return s.slice(0, -3) + "<font color='#8fbfa9' size='4'>" + s.slice(-3) + "</font>" }
            textFormat: Text.StyledText
            color: "#e8fff6"; font.pixelSize: 210 * u; font.bold: true; font.family: "Ubuntu"
        }
        Row {
            id: swBtns
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: swT.bottom; anchors.topMargin: 80 * u; spacing: 24 * u
            Btn {
                big: 1.3; primary: true
                label: win.swRun ? "Stop" : (win.swAcc ? "Wznow" : "Start")
                onClicked: { var n = Date.now(); win.nowMs = n; if (win.swRun) { win.swAcc = win.swAcc + n - win.swStart; win.swRun = false } else { win.swStart = n; win.swRun = true } }
            }
            Btn { big: 1.3; label: "Miedzyczas"; enabled_: win.swRun; onClicked: { var t = win.swNow(); var l = win.laps.slice(); l.unshift({ total: t, lap: t - win.lastLap }); win.laps = l; win.lastLap = t } }
            Btn { big: 1.3; label: "Zeruj"; danger: true; onClicked: { win.swRun = false; win.swAcc = 0; win.laps = []; win.lastLap = 0 } }
        }
        ListView {
            id: lapList
            anchors.top: swBtns.bottom; anchors.topMargin: 60 * u; anchors.bottom: parent.bottom; anchors.bottomMargin: 40 * u
            x: 100 * u; width: parent.width - 200 * u; clip: true
            model: win.laps
            property real best: { var v = win.laps.map(function(l) { return l.lap }); return v.length > 1 ? Math.min.apply(null, v) : -1 }
            property real worst: { var v = win.laps.map(function(l) { return l.lap }); return v.length > 1 ? Math.max.apply(null, v) : -1 }
            delegate: Item {
                width: lapList.width; height: 100 * u
                property color c: modelData.lap === lapList.best ? win.green : modelData.lap === lapList.worst ? win.red : "#e8fff6"
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Okrazenie " + (win.laps.length - index); color: parent.c; font.pixelSize: 40 * u; font.family: "Ubuntu" }
                Text { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 300 * u; text: fmt(modelData.lap, true); color: parent.c; font.pixelSize: 40 * u; font.bold: true; font.family: "Ubuntu" }
                Text { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; text: fmt(modelData.total, true); color: win.dim; font.pixelSize: 36 * u; font.family: "Ubuntu" }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2 * u; color: "#1d5440" }
            }
        }
    }

    // ---------- MINUTNIK ----------
    Item {
        anchors.top: top.bottom; anchors.bottom: parent.bottom; width: parent.width
        visible: win.tab === 1
        Canvas {
            id: ring
            anchors.horizontalCenter: parent.horizontalCenter; y: 90 * u
            width: 720 * u; height: width
            property real frac: win.tmLeft / (win.tmSet * 1000)
            property bool low: win.tmLeft < 10000 && (win.tmRun || win.ringing)
            onFracChanged: requestPaint()
            onLowChanged: requestPaint()
            onPaint: {
                var c = getContext("2d"), r = width / 2 - 30 * u
                c.reset(); c.lineWidth = 36 * u; c.lineCap = "round"
                c.strokeStyle = "#1d5440"; c.beginPath(); c.arc(width / 2, height / 2, r, 0, Math.PI * 2); c.stroke()
                if (frac > 0) {
                    c.strokeStyle = low ? "#ff5a5a" : "#3ddc84"
                    c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac); c.stroke()
                }
            }
            Text {
                anchors.centerIn: parent
                text: win.ringing ? "Czas minal!" : fmt(Math.ceil(win.tmLeft / 1000) * 1000, false)
                color: win.ringing ? win.red : "#e8fff6"; font.pixelSize: win.ringing ? 90 * u : 150 * u; font.bold: true; font.family: "Ubuntu"
            }
        }
        Row {
            id: setRow
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: ring.bottom; anchors.topMargin: 50 * u; spacing: 40 * u
            opacity: win.tmRun || win.ringing ? 0.35 : 1
            Repeater {
                model: [["minuty", 60], ["sekundy", 5]]
                Column {
                    spacing: 10 * u
                    Btn { anchors.horizontalCenter: parent.horizontalCenter; label: "+"; onClicked: win.setTo(win.tmSet + modelData[1]) }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: pad(index === 0 ? Math.floor(win.tmSet / 60) : win.tmSet % 60); color: "#e8fff6"; font.pixelSize: 90 * u; font.bold: true; font.family: "Ubuntu" }
                    Btn { anchors.horizontalCenter: parent.horizontalCenter; label: "-"; onClicked: win.setTo(win.tmSet - modelData[1]) }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[0]; color: win.dim; font.pixelSize: 30 * u; font.family: "Ubuntu" }
                }
            }
        }
        Flow {
            id: presets
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: setRow.bottom; anchors.topMargin: 50 * u
            width: Math.min(parent.width - 80 * u, 1100 * u); spacing: 16 * u
            Repeater {
                model: [1, 3, 5, 10, 15, 25]
                Btn { label: modelData + " min"; onClicked: win.setTo(modelData * 60) }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: presets.bottom; anchors.topMargin: 60 * u; spacing: 24 * u
            Btn {
                big: 1.3; primary: true
                label: win.ringing ? "Wylacz" : (win.tmRun ? "Pauza" : "Start")
                onClicked: {
                    if (win.ringing) return win.stopRing()
                    var n = Date.now()
                    if (win.tmRun) { win.tmLeft = win.tmEnd - n; win.tmRun = false }
                    else { if (win.tmLeft <= 0) win.tmLeft = win.tmSet * 1000; win.tmEnd = n + win.tmLeft; win.tmRun = true }
                }
            }
            Btn { big: 1.3; label: "Od nowa"; danger: true; onClicked: { win.ringing = false; win.tmRun = false; win.tmLeft = win.tmSet * 1000 } }
        }
    }
}
