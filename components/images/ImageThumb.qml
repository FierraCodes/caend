import QtQuick
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// Small rounded image preview: click opens it, the corner button removes it
StyledRect {
    id: root

    required property string path
    property int size: 72
    property bool removable: true

    signal remove

    implicitWidth: size
    implicitHeight: size
    radius: Tokens.rounding.medium
    color: Colours.tPalette.m3surfaceContainerHigh
    clip: true

    FadeImage {
        anchors.fill: parent
        source: root.path ? Qt.resolvedUrl(root.path) : ""
    }

    StateLayer {
        radius: root.radius
        onClicked: Qt.openUrlExternally(Qt.resolvedUrl(root.path))
    }

    IconButton {
        visible: root.removable
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Tokens.padding.extraSmall / 2
        type: IconButton.Filled
        isRound: true
        padding: 0
        font: Tokens.font.icon.small
        icon: "close"
        onClicked: root.remove()
    }
}
