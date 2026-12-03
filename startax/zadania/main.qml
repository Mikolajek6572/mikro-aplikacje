import QtQuick 2.9
import QtQuick.Window 2.2
import QtQuick.LocalStorage 2.0

// Lista zadan - MikroAplikacje, wersja na tablet Startax.
Window {
    id: win
    visible: true
    width: 1200; height: 1920
    color: "#06231a"
    title: "Lista zadan"
    readonly property real u: Math.min(width, height) / 1200
    readonly property color mint: "#7ff5c8"
    readonly property color green: "#3ddc84"
    readonly property color red: "#ff5a5a"
    readonly property color dim: "#8fbfa9"
    readonly property color line: "#1d5440"

    property var tasks: []
    property string filter: "all"
    property bool askClean: false

    function db() { return LocalStorage.openDatabaseSync("MikroZadania", "1.0", "Lista zadan", 1000000) }
    Component.onCompleted: {
        db().transaction(function(tx) {
            tx.executeSql("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)")
            var r = tx.executeSql("SELECT v FROM kv WHERE k = 'tasks'")
            try { tasks = r.rows.length ? JSON.parse(r.rows.item(0).v) : [] } catch (e) { tasks = [] }
        })
    }
    function save(list) {
        tasks = list
        var s = JSON.stringify(list)
        db().transaction(function(tx) { tx.executeSql("INSERT OR REPLACE INTO kv VALUES ('tasks', ?)", [s]) })
    }
    function update(id, fn) {
        save(tasks.map(function(t) { if (t.id !== id) return t; var c = JSON.parse(JSON.stringify(t)); fn(c); return c }))
    }
    function shownTasks() {
        return tasks.filter(function(t) { return filter === "all" || (filter === "done") === t.done })
            .sort(function(a, b) { return (a.done - b.done) || (b.star - a.star) || (a.at - b.at) })
    }
    function add() {
        var text = input.text.trim()
        if (!text) return
        var l = tasks.slice()
        l.push({ id: Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36), text: text, done: false, star: 0, at: Date.now() })
        save(l); input.text = ""
    }
    readonly property int doneCount: tasks.filter(function(t) { return t.done }).length

    Rectangle {
        id: top
        width: parent.width; height: 150 * u; color: "#04190f"
        Text { x: 50 * u; anchors.verticalCenter: parent.verticalCenter; text: "Lista <font color='#e8fff6'>zadan</font>"; textFormat: Text.StyledText; color: win.mint; font.pixelSize: 64 * u; font.bold: true; font.family: "Ubuntu" }
        Line3 { anchors.bottom: parent.bottom }
    }
    Row {
        id: addRow
        anchors.top: top.bottom; anchors.topMargin: 40 * u; x: 40 * u; spacing: 20 * u
        Rectangle {
            width: win.width - 80 * u - addBtn.width - 20 * u; height: 110 * u; radius: 24 * u; color: "#0a2e22"
            border.color: input.activeFocus ? win.mint : win.line; border.width: 3 * u
            TextInput {
                id: input; anchors.fill: parent; anchors.margins: 30 * u; verticalAlignment: TextInput.AlignVCenter
                color: "#e8fff6"; font.pixelSize: 40 * u; font.family: "Ubuntu"; maximumLength: 200; clip: true
                onAccepted: win.add()
            }
            Text { anchors.fill: input; verticalAlignment: Text.AlignVCenter; text: "Co masz do zrobienia?"; color: "#5f8c78"; font: input.font; visible: !input.text }
        }
        Btn { id: addBtn; label: "Dodaj"; primary: true; big: 1.15; onClicked: win.add() }
    }
    Rectangle {
        id: prog
        anchors.top: addRow.bottom; anchors.topMargin: 36 * u; x: 40 * u; width: parent.width - 80 * u; height: 22 * u; radius: 11 * u
        color: "#0a2e22"; border.color: win.line; border.width: 2 * u; clip: true
        Rectangle {
            height: parent.height; radius: parent.radius; color: win.green
            width: win.tasks.length ? parent.width * win.doneCount / win.tasks.length : 0
            Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        }
    }
    Item {
        id: info
        anchors.top: prog.bottom; anchors.topMargin: 24 * u; x: 40 * u; width: parent.width - 80 * u; height: 96 * u
        Text { anchors.verticalCenter: parent.verticalCenter; text: win.tasks.length ? "Zrobione " + win.doneCount + " z " + win.tasks.length : ""; color: win.dim; font.pixelSize: 32 * u; font.family: "Ubuntu" }
        Row {
            anchors.right: parent.right; spacing: 12 * u
            Btn { label: "Wszystkie"; primary: win.filter === "all"; onClicked: win.filter = "all" }
            Btn { label: "Do zrobienia"; primary: win.filter === "todo"; onClicked: win.filter = "todo" }
            Btn { label: "Zrobione"; primary: win.filter === "done"; onClicked: win.filter = "done" }
        }
    }
    ListView {
        id: list
        anchors.top: info.bottom; anchors.topMargin: 30 * u; anchors.bottom: cleanBtn.top; anchors.bottomMargin: 20 * u
        x: 40 * u; width: parent.width - 80 * u; clip: true; spacing: 16 * u
        model: { win.filter; return win.shownTasks() }
        delegate: Rectangle {
            width: list.width; height: Math.max(130 * u, label.paintedHeight + 60 * u); radius: 24 * u
            color: "#0e3828"; border.color: win.line; border.width: 2 * u
            Rectangle {
                id: chk
                x: 30 * u; anchors.verticalCenter: parent.verticalCenter; width: 70 * u; height: width; radius: 18 * u
                color: modelData.done ? win.green : "transparent"; border.color: win.green; border.width: 5 * u
                Text { anchors.centerIn: parent; text: modelData.done ? "✓" : ""; color: "#04150e"; font.pixelSize: 50 * u; font.bold: true }
            }
            MouseArea { x: 0; width: 140 * u; height: parent.height; onClicked: win.update(modelData.id, function(t) { t.done = !t.done }) }
            Text {
                id: label
                anchors.left: chk.right; anchors.leftMargin: 30 * u; anchors.right: star.left; anchors.rightMargin: 20 * u; anchors.verticalCenter: parent.verticalCenter
                text: modelData.text; wrapMode: Text.Wrap
                color: modelData.done ? win.dim : "#e8fff6"; font.strikeout: modelData.done
                font.pixelSize: 40 * u; font.family: "Ubuntu"
            }
            Text {
                id: star
                anchors.right: del.left; anchors.rightMargin: 20 * u; anchors.verticalCenter: parent.verticalCenter
                text: "★"; color: modelData.star ? win.red : "#3d6b58"; font.pixelSize: 64 * u
                MouseArea { anchors.fill: parent; anchors.margins: -20 * u; onClicked: win.update(modelData.id, function(t) { t.star = t.star ? 0 : 1 }) }
            }
            Text {
                id: del
                anchors.right: parent.right; anchors.rightMargin: 36 * u; anchors.verticalCenter: parent.verticalCenter
                text: "✕"; color: win.dim; font.pixelSize: 52 * u
                MouseArea { anchors.fill: parent; anchors.margins: -20 * u; onClicked: { var id = modelData.id; win.save(win.tasks.filter(function(t) { return t.id !== id })) } }
            }
        }
        Text {
            anchors.centerIn: parent; visible: list.count === 0; horizontalAlignment: Text.AlignHCenter
            text: win.filter === "done" ? "Nic jeszcze nie zrobione" : (win.filter === "todo" && win.tasks.length ? "Wszystko zrobione!" : "Brak zadan - dopisz cos na gorze")
            color: win.dim; font.pixelSize: 38 * u; font.family: "Ubuntu"
        }
    }
    Btn {
        id: cleanBtn
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 40 * u
        label: win.askClean ? "Na pewno usunac " + win.doneCount + " zrobionych?" : "Usun zrobione"
        danger: true; enabled_: win.doneCount > 0
        onClicked: {
            if (!win.askClean) { win.askClean = true; askT.restart(); return }
            win.askClean = false
            win.save(win.tasks.filter(function(t) { return !t.done }))
        }
        Timer { id: askT; interval: 4000; onTriggered: win.askClean = false }
    }
}
