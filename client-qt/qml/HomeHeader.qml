import QtQuick
import "Theme.js" as Theme

Item {
    id: header
    required property bool replayEnabled
    property bool editEnabled: true
    required property bool searchEnabled
    signal editRequested()
    signal searchRequested()
    signal replayRequested()
    signal settingsRequested()

    FontLoader { id: brandFont; source: "art/Oxanium.ttf" }
    Image {
        id: logo
        objectName: "homeLogo"
        source: "art/sidera.ico"
        width: 36; height: 36; mipmap: true
        anchors.verticalCenter: parent.verticalCenter
    }
    Row {
        anchors.left: logo.right; anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Text {
            text: "SIDERA"; color: Theme.text
            font.family: brandFont.name; font.pixelSize: 24; font.letterSpacing: 3; font.bold: true
            anchors.baseline: game.baseline
        }
        Text {
            id: game
            text: "YGO"; color: Theme.accent(header.Window.window)
            font.family: brandFont.name; font.pixelSize: 17; font.letterSpacing: 2; font.bold: true
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    component ShortcutButton: UiButton {
        id: button
        required property int glyph
        width: glyph === 6 ? 78 : glyph === 5 ? 92 : 106; height: 40
        leftPadding: 0; rightPadding: 0
        background: Rectangle {
            radius: Theme.actionRadius
            color: button.down ? Theme.buttonDown : button.hovered ? Theme.buttonHover : "transparent"
            border.color: button.visualFocus ? Theme.own : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
            Rectangle {
                visible: button.glyph !== 4
                width: 1; height: 16; anchors.verticalCenter: parent.verticalCenter
                color: "#42acc8ed"
            }
        }
        contentItem: Item {
            opacity: button.enabled ? 1 : 0.5
            Row {
                anchors.centerIn: parent; spacing: 7
                HomeIcon {
                    glyph: button.glyph; width: 18; ink: Theme.accent(header.Window.window)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: button.text; color: Theme.text
                    font.family: button.font.family; font.pixelSize: 14; font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
    Rectangle {
        anchors.right: parent.right
        width: nav.width + 16; height: parent.height; radius: 5
        color: "#60101f3b"; border.color: "transparent"
        Row {
            id: nav
            anchors.centerIn: parent
            ShortcutButton { objectName: "homeEdit"; glyph: 4; text: "卡组编辑"; enabled: header.editEnabled; onClicked: header.editRequested() }
            ShortcutButton { objectName: "homeSearch"; glyph: 7; text: "卡片查询"; enabled: header.searchEnabled; onClicked: header.searchRequested() }
            ShortcutButton { objectName: "homeReplay"; glyph: 5; text: "录像库"; enabled: header.replayEnabled; onClicked: header.replayRequested() }
            ShortcutButton { objectName: "homeSettings"; glyph: 6; text: "设置"; onClicked: header.settingsRequested() }
        }
    }
}
