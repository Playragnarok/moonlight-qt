import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

ToolButton {
    id: control
    property string iconSource
    property string labelText: ""
    property bool primaryAccent: false
    property bool blueAccent: false

    readonly property bool isHighlighted: control.activeFocus || control.hovered || control.down

    activeFocusOnTab: true
    padding: 0
    leftPadding: labelText !== "" ? 14 : 10
    rightPadding: labelText !== "" ? 16 : 10
    topPadding: 6
    bottomPadding: 6

    Layout.preferredHeight: 42
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: Math.max(42, contentRow.implicitWidth + leftPadding + rightPadding)
    implicitHeight: 42

    scale: control.down ? 0.97 : (isHighlighted ? 1.04 : 1.0)
    Behavior on scale {
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }

    background: Rectangle {
        radius: height / 2
        color: {
            if (control.down) {
                if (control.blueAccent) return "#1E40AF"
                return control.primaryAccent ? "#1E8E3E" : "#E628303B"
            }
            if (control.isHighlighted) {
                if (control.blueAccent) return "#E62563EB"
                return control.primaryAccent ? "#E6168A16" : "#DC202630"
            }
            if (control.blueAccent) return "#CC1D4ED8"
            return control.primaryAccent ? "#CC107C10" : "#AA14181F"
        }
        border.width: control.isHighlighted ? 2 : 1
        border.color: {
            if (control.isHighlighted) {
                return control.blueAccent ? "#60A5FA" : "#2ECC40"
            }
            if (control.blueAccent) return "#6660A5FA"
            return control.primaryAccent ? "#552ECC40" : "#28FFFFFF"
        }

        Behavior on border.color {
            ColorAnimation { duration: 120 }
        }
        Behavior on color {
            ColorAnimation { duration: 120 }
        }
    }

    contentItem: RowLayout {
        id: contentRow
        spacing: control.labelText !== "" ? 8 : 0

        Image {
            id: btnIcon
            source: control.iconSource
            sourceSize.width: 20
            sourceSize.height: 20
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
            Layout.alignment: Qt.AlignVCenter
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: control.iconSource !== ""
        }

        Label {
            text: control.labelText
            visible: control.labelText !== ""
            color: "#F9FAFB"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignVCenter
        }
    }

    Keys.onReturnPressed: {
        clicked()
    }

    Keys.onEnterPressed: {
        clicked()
    }

    Keys.onRightPressed: {
        nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocus)
    }

    Keys.onLeftPressed: {
        nextItemInFocusChain(false).forceActiveFocus(Qt.TabFocus)
    }
}
