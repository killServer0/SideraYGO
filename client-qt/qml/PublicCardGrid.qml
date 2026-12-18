import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: panel
    required property var codes
    required property string title
    property color accent: Theme.opponent
    property bool siding: false
    property int sideColumns: 4
    property int selectedCode: 0
    signal seriesRequested(string name)
    visible: codes.length > 0
    implicitHeight: codes.length ? cards.y + Math.ceil(codes.length / cards.columns) * cards.cellHeight : 0

    Label {
        id: heading
        text: panel.title
        color: panel.accent
        font.pixelSize: 16
        font.weight: Font.DemiBold
    }
    Rectangle {
        anchors.left: heading.right; anchors.leftMargin: 12
        anchors.right: parent.right; anchors.verticalCenter: heading.verticalCenter
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(panel.accent,0.42) }
            GradientStop { position: 1; color: Qt.alpha(panel.accent,0.04) }
        }
    }
    GridView {
        id: cards
        y: 32
        width: parent.width
        height: Math.max(0,parent.height-y)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: panel.codes
        readonly property int columns: panel.siding ? Math.max(2,Math.min(panel.sideColumns,Math.floor((width-8)/56))) : 8
        cellWidth: Math.max(8,Math.floor((width-(panel.siding ? 8 : 0))/columns))
        cellHeight: Math.round(Math.max(1,cellWidth-6)*254/177)+6
        ScrollBar.vertical: ScrollBar { policy: cards.contentHeight>cards.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
        delegate: CardTile {
            required property int modelData
            objectName: "publicCard-"+modelData
            width: cards.cellWidth-6
            height: cards.cellHeight-6
            compact: true
            cardData: client.cardInfo(modelData)
            previewByCode: panel.siding
            scale: hovered ? 1.035 : 1
            z: hovered ? 1 : 0
            edgeColor: panel.accent
            onClicked: {
                panel.selectedCode=modelData
                Window.window.showCardReference(panel,modelData)
            }
        }
    }
}
