import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

// Which apps are using the mic, camera or screen
ColumnLayout {
    spacing: Tokens.spacing.small

    StyledText {
        visible: !Privacy.active
        text: Tr.tr("Nothing is using your mic, camera or screen")
    }

    StyledText {
        visible: Privacy.micActive
        text: Tr.tr("Microphone: %1").arg(Privacy.micApps.join(", "))
    }

    StyledText {
        visible: Privacy.cameraActive
        text: Tr.tr("Camera: %1").arg(Privacy.cameraApps.join(", "))
    }

    StyledText {
        visible: Privacy.screenActive
        text: Tr.tr("Screen share: %1").arg(Privacy.screenApps.join(", "))
    }
}
