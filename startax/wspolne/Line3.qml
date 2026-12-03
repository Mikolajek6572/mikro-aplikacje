import QtQuick 2.9

// kreska Startax: mieta, zielen, czerwien
Row {
    width: parent ? parent.width : 0
    height: 6
    Rectangle { width: parent.width * 0.45; height: parent.height; color: "#7ff5c8" }
    Rectangle { width: parent.width * 0.40; height: parent.height; color: "#3ddc84" }
    Rectangle { width: parent.width * 0.15; height: parent.height; color: "#ff5a5a" }
}
