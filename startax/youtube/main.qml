import QtQuick 2.9
import QtQuick.Window 2.2

// YouTube dla starszego programu aktualizacji (sprzed Startax 0.5.3): otwiera m.youtube.com w przegladarce systemu.
Window {
    visible: true
    width: 1200; height: 1920
    color: "#06231a"
    title: "YouTube"
    Text { anchors.centerIn: parent; text: "Otwieram YouTube w przegladarce..."; color: "#7ff5c8"; font.pixelSize: 40 }
    Timer { interval: 300; running: true; onTriggered: { Qt.openUrlExternally("https://m.youtube.com"); quitT.start() } }
    Timer { id: quitT; interval: 1500; onTriggered: Qt.quit() }
}
