pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.services

StyledRect {
    id: root

    readonly property bool hasUpdates: Updates.count > 0
    readonly property bool hasError: !Updates.loading && Updates.error.length > 0
    readonly property color colour: hasError ? Colours.palette.error : hasUpdates ? Colours.palette.tertiary : Colours.palette.secondary

    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: layout.implicitHeight + Tokens.padding.small * 2

    color: Qt.alpha(Colours.tPalette.surfaceContainer, Colours.tPalette.surfaceContainer.a)
    radius: Tokens.rounding.full

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            Quickshell.execDetached([...GlobalConfig.general.apps.terminal, "-e", "eos-update"]);
        }
    }

    Column {
        id: layout

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        MaterialIcon {
            anchors.horizontalCenter: parent.horizontalCenter

            text: root.hasError ? "sync_problem" : root.hasUpdates ? "system_update" : "system_update_alt"
            color: root.colour
            animate: true
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 1
            width: parent.width * 0.8
            color: root.colour
            opacity: 0.2
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.hasUpdates

            horizontalAlignment: StyledText.AlignHCenter
            text: Updates.count.toString()
            font: Tokens.font.mono.builders.small.weight(Font.Bold).build()
            color: root.colour
        }
    }

    Behavior on implicitHeight {
        Anim {
            type: Anim.DefaultSpatial
        }
    }
}
