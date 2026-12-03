import QtQuick 2.9
import QtQuick.Window 2.2

// przycisk MikroAplikacji (Startax): zwykly, glowny (zielony) albo czerwony
Rectangle {
    id: b
    property string label: ""
    property bool primary: false
    property bool danger: false
    property bool enabled_: true
    property real big: 1
    signal clicked()
    readonly property real u: (Window.window ? Math.min(Window.window.width, Window.window.height) : 1200) / 1200
    width: Math.max(150 * u * big, t.implicitWidth + 64 * u * big)
    height: 96 * u * big
    radius: 22 * u
    opacity: enabled_ ? 1 : 0.4
    color: ma.pressed ? (primary ? "#7ff5c8" : "#1d5440") : (primary ? "#3ddc84" : "#0e3828")
    border.color: danger ? "#ff5a5a" : (primary ? "#3ddc84" : "#1d5440")
    border.width: 3 * u
    scale: ma.pressed ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: 80 } }
    Text {
        id: t
        anchors.centerIn: parent
        text: b.label
        color: b.primary ? "#04150e" : (b.danger ? "#ff5a5a" : "#e8fff6")
        font.pixelSize: 36 * b.u * b.big; font.bold: b.primary; font.family: "Ubuntu"
    }
    MouseArea { id: ma; anchors.fill: parent; enabled: b.enabled_; onClicked: b.clicked() }
}
