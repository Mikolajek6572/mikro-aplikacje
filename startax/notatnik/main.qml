import QtQuick 2.9
import QtQuick.Window 2.2
import QtQuick.LocalStorage 2.0

// Notatnik - MikroAplikacje, wersja na tablet Startax (te same funkcje co na komputerze, bez zapisu do pliku).
Window {
    id: win
    visible: true
    width: 1200; height: 1920
    color: "#06231a"
    title: "Notatnik"
    readonly property real u: Math.min(width, height) / 1200
    readonly property color mint: "#7ff5c8"
    readonly property color green: "#3ddc84"
    readonly property color red: "#ff5a5a"
    readonly property color txt: "#e8fff6"
    readonly property color dim: "#8fbfa9"
    readonly property color panel: "#0e3828"
    readonly property color line: "#1d5440"
    readonly property var colors: ["#3ddc84", "#7ff5c8", "#ff5a5a", "#ffc93c"]

    property var notes: []
    property var cur: null
    property int rev: 0
    property bool loading: false

    function db() { return LocalStorage.openDatabaseSync("MikroNotatnik", "1.0", "Notatnik", 2000000) }
    function load() {
        db().transaction(function(tx) {
            tx.executeSql("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)")
            var r = tx.executeSql("SELECT v FROM kv WHERE k = 'notes'")
            try { notes = r.rows.length ? JSON.parse(r.rows.item(0).v) : [] } catch (e) { notes = [] }
        })
    }
    function store() {
        var s = JSON.stringify(notes)
        db().transaction(function(tx) { tx.executeSql("INSERT OR REPLACE INTO kv VALUES ('notes', ?)", [s]) })
        rev++
    }
    function sorted() {
        var q = search.text.trim().toLowerCase()
        return notes.filter(function(n) { return !q || (n.title + " " + n.body).toLowerCase().indexOf(q) >= 0 })
            .sort(function(a, b) { return (b.pin - a.pin) || (b.at - a.at) })
    }
    function when(t) {
        var d = new Date(t), m = ["sty", "lut", "mar", "kwi", "maj", "cze", "lip", "sie", "wrz", "paz", "lis", "gru"]
        return d.getDate() + " " + m[d.getMonth()] + ", " + ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
    }
    function openNote(m) {
        // szukam po id w notes (model listy moze dac kopie)
        var n = null
        for (var i = 0; i < notes.length; i++) if (notes[i].id === m.id) n = notes[i]
        if (!n) return
        loading = true
        cur = n
        titleIn.text = n.title; bodyIn.text = n.body
        loading = false
        editor.visible = true
    }
    function add() {
        var n = { id: Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36), title: "", body: "", color: colors[0], pin: 0, at: Date.now() }
        notes.push(n); store(); openNote(n); titleIn.forceActiveFocus()
    }
    function changed() {
        if (loading || !cur || (cur.title === titleIn.text && cur.body === bodyIn.text)) return
        cur.title = titleIn.text; cur.body = bodyIn.text; cur.at = Date.now()
        saveT.restart()
    }
    Timer { id: saveT; interval: 400; onTriggered: store() }
    Component.onCompleted: load()

    // ---------- lista ----------
    Item {
        anchors.fill: parent
        visible: !editor.visible
        Rectangle {
            id: top
            width: parent.width; height: 150 * u; color: "#04190f"
            Text { x: 50 * u; anchors.verticalCenter: parent.verticalCenter; text: "Notatnik"; color: win.mint; font.pixelSize: 64 * u; font.bold: true; font.family: "Ubuntu" }
            Btn { anchors.right: parent.right; anchors.rightMargin: 40 * u; anchors.verticalCenter: parent.verticalCenter; label: "+ Nowa"; primary: true; onClicked: add() }
            Line3 { anchors.bottom: parent.bottom }
        }
        Rectangle {
            id: searchBox
            anchors.top: top.bottom; anchors.topMargin: 30 * u; x: 40 * u; width: parent.width - 80 * u; height: 100 * u
            radius: 22 * u; color: "#0a2e22"; border.color: search.activeFocus ? win.mint : win.line; border.width: 3 * u
            TextInput { id: search; anchors.fill: parent; anchors.margins: 28 * u; verticalAlignment: TextInput.AlignVCenter; color: win.txt; font.pixelSize: 36 * u; font.family: "Ubuntu"; clip: true; onTextChanged: rev++ }
            Text { anchors.fill: search; verticalAlignment: Text.AlignVCenter; text: "Szukaj w notatkach..."; color: "#5f8c78"; font: search.font; visible: !search.text && !search.activeFocus }
        }
        ListView {
            id: list
            anchors.top: searchBox.bottom; anchors.topMargin: 20 * u; anchors.bottom: parent.bottom
            x: 40 * u; width: parent.width - 80 * u; clip: true; spacing: 14 * u
            model: { win.rev; return sorted() }
            delegate: Rectangle {
                width: list.width; height: 170 * u; radius: 22 * u; color: win.panel; border.color: win.line; border.width: 2 * u
                Rectangle { x: 18 * u; y: 30 * u; width: 10 * u; height: parent.height - 60 * u; radius: 5 * u; color: modelData.color }
                Column {
                    x: 52 * u; y: 24 * u; width: parent.width - 120 * u; spacing: 6 * u
                    Text { width: parent.width; text: modelData.title || "Bez tytulu"; color: win.txt; font.pixelSize: 40 * u; font.bold: true; font.family: "Ubuntu"; elide: Text.ElideRight }
                    Text { width: parent.width; text: modelData.body.split("\n")[0] || "Pusta notatka"; color: win.dim; font.pixelSize: 30 * u; font.family: "Ubuntu"; elide: Text.ElideRight }
                    Text { text: when(modelData.at); color: "#5f8c78"; font.pixelSize: 26 * u; font.family: "Ubuntu" }
                }
                Text { visible: modelData.pin === 1; anchors.right: parent.right; anchors.rightMargin: 30 * u; y: 26 * u; text: "PRZYPIETA"; color: win.red; font.pixelSize: 22 * u; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: openNote(modelData) }
            }
            Text {
                anchors.centerIn: parent; visible: list.count === 0
                text: search.text ? "Nic nie znalazlem" : "Nie masz jeszcze notatek.\nStuknij \"+ Nowa\"."
                horizontalAlignment: Text.AlignHCenter; color: win.dim; font.pixelSize: 36 * u; font.family: "Ubuntu"
            }
        }
    }

    // ---------- edycja ----------
    Item {
        id: editor
        anchors.fill: parent
        visible: false
        onVisibleChanged: if (!visible) { saveT.stop(); if (cur) store(); cur = null; Qt.inputMethod.hide() }
        Rectangle {
            id: etop
            width: parent.width; height: 150 * u; color: "#04190f"
            Btn { x: 30 * u; anchors.verticalCenter: parent.verticalCenter; label: "< Notatki"; onClicked: editor.visible = false }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 30 * u; anchors.verticalCenter: parent.verticalCenter; spacing: 16 * u
                Repeater {
                    model: win.colors
                    Rectangle {
                        width: 64 * u; height: width; radius: width / 2; color: modelData; anchors.verticalCenter: parent.verticalCenter
                        border.color: win.txt; border.width: (win.rev, cur && cur.color === modelData) ? 5 * u : 0
                        MouseArea { anchors.fill: parent; anchors.margins: -10 * u; onClicked: { cur.color = modelData; store() } }
                    }
                }
                Btn { label: (win.rev, cur && cur.pin) ? "Odepnij" : "Przypnij"; onClicked: { cur.pin = cur.pin ? 0 : 1; store() } }
                Btn { label: "Usun"; danger: true; onClicked: confirmDel.visible = true }
            }
            Line3 { anchors.bottom: parent.bottom }
        }
        TextInput {
            id: titleIn
            anchors.top: etop.bottom; anchors.topMargin: 40 * u; x: 50 * u; width: parent.width - 100 * u
            color: win.txt; font.pixelSize: 56 * u; font.bold: true; font.family: "Ubuntu"; maximumLength: 120; clip: true
            onTextChanged: changed()
            Text { anchors.fill: parent; text: "Tytul"; color: "#5f8c78"; font: parent.font; visible: !parent.text }
        }
        Flickable {
            id: fl
            anchors.top: titleIn.bottom; anchors.topMargin: 24 * u; anchors.bottom: foot.top
            x: 50 * u; width: parent.width - 100 * u; clip: true
            contentHeight: Math.max(height, bodyIn.paintedHeight + 200 * u)
            function ensureVisible(r) {
                if (contentY >= r.y) contentY = r.y
                else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height + 40 * u
            }
            TextEdit {
                id: bodyIn
                width: fl.width; height: fl.contentHeight
                color: win.txt; font.pixelSize: 38 * u; font.family: "Ubuntu"; wrapMode: TextEdit.Wrap
                selectByMouse: true
                onTextChanged: changed()
                onCursorRectangleChanged: fl.ensureVisible(cursorRectangle)
                Text { text: "Pisz tutaj... wszystko zapisuje sie samo."; color: "#5f8c78"; font: parent.font; visible: !parent.text }
            }
        }
        Text {
            id: foot
            anchors.bottom: parent.bottom; anchors.bottomMargin: 30 * u; x: 50 * u
            property int words: (bodyIn.text.trim().match(/\S+/g) || []).length
            text: words + " slow  ·  " + bodyIn.text.length + " znakow  ·  zapisuje sie samo"
            color: win.dim; font.pixelSize: 28 * u; font.family: "Ubuntu"
        }
        Rectangle {
            id: confirmDel
            anchors.fill: parent; color: "#cc000000"; visible: false
            MouseArea { anchors.fill: parent }
            Rectangle {
                anchors.centerIn: parent; width: 900 * u; height: 380 * u; radius: 30 * u; color: win.panel; border.color: win.line; border.width: 3 * u
                Text { x: 50 * u; y: 50 * u; width: parent.width - 100 * u; text: "Usunac te notatke?"; color: win.txt; font.pixelSize: 46 * u; font.bold: true; font.family: "Ubuntu" }
                Text { x: 50 * u; y: 125 * u; width: parent.width - 100 * u; text: "Tego nie da sie cofnac."; color: win.dim; font.pixelSize: 32 * u; font.family: "Ubuntu" }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 50 * u; anchors.bottom: parent.bottom; anchors.bottomMargin: 50 * u; spacing: 20 * u
                    Btn { label: "Anuluj"; onClicked: confirmDel.visible = false }
                    Btn { label: "Usun"; danger: true; onClicked: {
                        var c = cur
                        notes = notes.filter(function(n) { return n !== c })
                        confirmDel.visible = false; cur = null; store(); editor.visible = false
                    } }
                }
            }
        }
    }
}
