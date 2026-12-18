import QtQuick

Image {
    id: face
    required property var record
    property string fallback: record?.image || ""
    readonly property var display: typeof client !== "undefined" ? client.cardDisplay : null
    readonly property int number: display && display.pictures !== "local" && record?.known !== false
        && record?.kind !== "hidden" ? record?.code || 0 : 0
    property int revision: 0
    readonly property string faceUrl: {
        if (!number || display.pictures === "local") return fallback
        const refresh = revision
        return display.picture(number) || fallback
    }
    source: faceUrl.endsWith(".webp") && faceUrl !== fallback
        ? "image://cardpicture/" + encodeURIComponent(faceUrl) : faceUrl
    retainWhileLoading: false
    Connections {
        target: face.number ? face.display : null
        function onPictureReady(code) { if (code === face.number) ++face.revision }
    }
}
