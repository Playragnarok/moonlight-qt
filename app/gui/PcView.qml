import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

import ComputerModel 1.0

import ComputerManager 1.0
import StreamingPreferences 1.0
import SystemProperties 1.0
import SdlGamepadKeyNavigation 1.0

CenteredGridView {
    property ComputerModel computerModel : createModel()

    id: pcGrid
    focus: true
    activeFocusOnTab: true
    topMargin: 28
    bottomMargin: 28
    cellWidth: 326; cellHeight: 344;
    objectName: qsTr("Computers")

    function osIconSource(hostOs) {
        return window.osIconSource(hostOs)
    }

    function osDisplayName(hostOs) {
        return window.osDisplayName(hostOs)
    }

    function osTintColor(hostOs) {
        return window.osTintColor(hostOs)
    }

    Component.onCompleted: {
        // Don't show any highlighted item until interacting with them.
        // We do this here instead of onActivated to avoid losing the user's
        // selection when backing out of a different page of the app.
        currentIndex = -1
    }

    // Note: Any initialization done here that is critical for streaming must
    // also be done in CliStartStreamSegue.qml, since this code does not run
    // for command-line initiated streams.
    StackView.onActivated: {
        // Setup signals on CM
        ComputerManager.computerAddCompleted.connect(addComplete)

        // Highlight the first item if a gamepad is connected
        if (currentIndex === -1 && SdlGamepadKeyNavigation.getConnectedGamepads() > 0) {
            currentIndex = 0
        }
    }

    StackView.onDeactivating: {
        ComputerManager.computerAddCompleted.disconnect(addComplete)
    }

    function pairingComplete(error)
    {
        // Close the PIN dialog
        pairDialog.close()

        // Display a failed dialog if we got an error
        if (error !== undefined) {
            errorDialog.text = error
            errorDialog.helpText = ""
            errorDialog.open()
        }
    }

    function addComplete(success, detectedPortBlocking)
    {
        if (!success) {
            errorDialog.text = qsTr("Unable to connect to the specified PC.")

            if (detectedPortBlocking) {
                errorDialog.text += "\n\n" + qsTr("This PC's Internet connection is blocking Moonlight. Streaming over the Internet may not work while connected to this network.")
            }
            else {
                errorDialog.helpText = qsTr("Click the Help button for possible solutions.")
            }

            errorDialog.open()
        }
    }

    function createModel()
    {
        var model = Qt.createQmlObject('import ComputerModel 1.0; ComputerModel {}', parent, '')
        model.initialize(ComputerManager)
        model.pairingCompleted.connect(pairingComplete)
        model.connectionTestCompleted.connect(testConnectionDialog.connectionTestComplete)
        return model
    }

    // Empty state Xbox glass card
    Rectangle {
        anchors.centerIn: parent
        visible: pcGrid.count === 0
        width: Math.min(parent.width - 48, 620)
        height: emptyStateCol.implicitHeight + 48
        radius: 18
        color: "#BF12161C"
        border.width: 1
        border.color: "#28FFFFFF"

        ColumnLayout {
            id: emptyStateCol
            anchors.centerIn: parent
            width: parent.width - 48
            spacing: 14

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                BusyIndicator {
                    id: searchSpinner
                    visible: StreamingPreferences.enableMdns
                    running: visible
                }

                Label {
                    Layout.fillWidth: true
                    elide: Label.ElideRight
                    text: StreamingPreferences.enableMdns ? qsTr("Searching for compatible hosts on your local network...")
                                                          : qsTr("Automatic PC discovery is disabled. Add your PC manually.")
                    font.pixelSize: 18
                    font.weight: Font.Medium
                    color: "#F3F4F6"
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }

            Label {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("Tip: Use 'Add PC' in the top bar or press Ctrl+N to connect by IP address.")
                font.pixelSize: 13
                color: "#9CA3AF"
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
            }
        }
    }

    model: computerModel

    delegate: NavigableItemDelegate {
        id: pcCard
        width: 308; height: 326;
        grid: pcGrid
        padding: 16

        readonly property bool isCardActive: hovered || highlighted

        property alias pcContextMenu : pcContextMenuLoader.item

        scale: isCardActive ? 1.035 : 1.0
        Behavior on scale {
            NumberAnimation {
                duration: 135
                easing.type: Easing.OutCubic
            }
        }

        // Xbox-style Acrylic Card Background with Signature Green Focus Ring
        background: Item {
            // Outer Xbox green glow ring when active
            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                radius: 20
                color: "transparent"
                border.width: pcCard.isCardActive ? 4 : 0
                border.color: "#452ECC40"
                visible: pcCard.isCardActive
            }

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: pcCard.isCardActive ? "#E61B212A" : "#C411151B"
                border.width: pcCard.isCardActive ? 2.5 : 1
                border.color: pcCard.isCardActive ? "#2ECC40" : "#24FFFFFF"

                Behavior on color {
                    ColorAnimation { duration: 135 }
                }
                Behavior on border.color {
                    ColorAnimation { duration: 135 }
                }

                // Top highlight accent line inside card when active
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    height: 2
                    radius: 1
                    color: "#2ECC40"
                    visible: pcCard.isCardActive
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 10

            // Top row: OS tag pill (left) + Status badge pill (right)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    id: osBadge
                    radius: 12
                    color: pcGrid.osTintColor(model.hostOs)
                    border.width: 1
                    border.color: "#2EFFFFFF"
                    implicitWidth: osBadgeRow.implicitWidth + 16
                    implicitHeight: 24

                    RowLayout {
                        id: osBadgeRow
                        anchors.centerIn: parent
                        spacing: 5

                        Image {
                            source: pcGrid.osIconSource(model.hostOs)
                            sourceSize.width: 14
                            sourceSize.height: 14
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Label {
                            id: osBadgeLabel
                            text: pcGrid.osDisplayName(model.hostOs)
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: "#F3F4F6"
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    id: statusPill
                    radius: 11
                    color: "#40000000"
                    border.width: 1
                    border.color: {
                        if (model.statusUnknown) return "#33FFFFFF"
                        if (!model.online) return "#339CA3AF"
                        if (!model.paired) return "#55F59E0B"
                        if (model.busy) return "#5538BDF8"
                        return "#662ECC40"
                    }
                    implicitWidth: statusPillRow.implicitWidth + 16
                    implicitHeight: 24

                    RowLayout {
                        id: statusPillRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 7
                            Layout.preferredHeight: 7
                            Layout.alignment: Qt.AlignVCenter
                            radius: 3.5
                            visible: !model.statusUnknown
                            color: {
                                if (!model.online) return "#6B7280"
                                if (!model.paired) return "#F59E0B"
                                if (model.busy) return "#38BDF8"
                                return "#2ECC40"
                            }
                        }

                        Label {
                            text: {
                                if (model.statusUnknown) return qsTr("Checking...")
                                if (!model.online) return qsTr("Offline")
                                if (!model.paired) return qsTr("Unpaired")
                                if (model.busy) return qsTr("Streaming")
                                return qsTr("Online")
                            }
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: {
                                if (model.statusUnknown) return "#D1D5DB"
                                if (!model.online) return "#9CA3AF"
                                if (!model.paired) return "#FCD34D"
                                if (model.busy) return "#7DD3FC"
                                return "#86EFAC"
                            }
                        }
                    }
                }
            }

            // Center OS Icon Stage
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    id: iconBackdrop
                    anchors.centerIn: parent
                    width: 148
                    height: 148
                    radius: 34
                    color: pcCard.isCardActive ? "#242ECC40" : "#14FFFFFF"
                    border.width: 1
                    border.color: pcCard.isCardActive ? "#552ECC40" : "#1EFFFFFF"

                    Behavior on color {
                        ColorAnimation { duration: 150 }
                    }

                    Image {
                        id: pcIcon
                        anchors.centerIn: parent
                        source: pcGrid.osIconSource(model.hostOs)
                        sourceSize {
                            width: 104
                            height: 104
                        }
                        width: 104
                        height: 104
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        opacity: model.online ? 1.0 : 0.45
                    }

                    // Corner badge for offline / unpaired state so OS icon stays visible
                    Rectangle {
                        id: stateBadge
                        width: 40
                        height: 40
                        radius: 20
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: -4
                        visible: !model.statusUnknown && (!model.online || !model.paired)
                        color: "#E6161B22"
                        border.width: 1.5
                        border.color: !model.online ? "#EF4444" : "#F59E0B"

                        Image {
                            id: stateIcon
                            anchors.centerIn: parent
                            source: !model.online ? "qrc:/res/warning_FILL1_wght300_GRAD200_opsz24.svg" : "qrc:/res/baseline-lock-24px.svg"
                            sourceSize {
                                width: 22
                                height: 22
                            }
                            width: 22
                            height: 22
                        }
                    }

                    BusyIndicator {
                        id: statusUnknownSpinner
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: -2
                        width: 36
                        height: 36
                        visible: model.statusUnknown
                        running: visible
                    }
                }
            }

            // Bottom Info: PC Name + Currently Connected IP Address
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Label {
                    id: pcNameText
                    text: model.name
                    Layout.fillWidth: true
                    font.pixelSize: 21
                    font.bold: true
                    color: "#FFFFFF"
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: ipPill
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Math.min(parent.width, ipRow.implicitWidth + 22)
                    implicitHeight: 28
                    radius: 14
                    color: model.online ? "#26107C10" : "#26FFFFFF"
                    border.width: 1
                    border.color: model.online ? "#552ECC40" : "#22FFFFFF"

                    RowLayout {
                        id: ipRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 7
                            Layout.preferredHeight: 7
                            Layout.alignment: Qt.AlignVCenter
                            radius: 3.5
                            color: model.online ? "#2ECC40" : "#6B7280"
                        }

                        Label {
                            id: pcIpText
                            text: model.activeAddress ? model.activeAddress : qsTr("IP unavailable")
                            font.pixelSize: 13
                            font.family: "monospace"
                            font.weight: Font.Medium
                            color: model.online ? "#D1FAE5" : "#9CA3AF"
                            elide: Text.ElideRight
                            Layout.maximumWidth: 230
                        }
                    }
                }
            }
        }

        // Display a tooltip with the full name & IP if truncated
        ToolTip.text: model.name + (model.activeAddress ? (" (" + model.activeAddress + ")") : "")
        ToolTip.delay: 1000
        ToolTip.timeout: 5000
        ToolTip.visible: (hovered || highlighted) && (pcNameText.truncated || pcIpText.truncated)

        Loader {
            id: pcContextMenuLoader
            asynchronous: true
            sourceComponent: NavigableMenu {
                id: pcContextMenu
                initiator: pcContextMenuLoader.parent
                MenuItem {
                    text: qsTr("PC Status: %1").arg(model.online ? qsTr("Online") : qsTr("Offline"))
                    font.bold: true
                    enabled: false
                }
                NavigableMenuItem {
                    text: qsTr("View All Apps")
                    onTriggered: {
                        var component = Qt.createComponent("AppView.qml")
                        var appView = component.createObject(stackView, {"computerIndex": index, "objectName": model.name, "showHiddenGames": true})
                        stackView.push(appView)
                    }
                    visible: model.online && model.paired
                }
                NavigableMenuItem {
                    text: qsTr("Wake PC")
                    onTriggered: computerModel.wakeComputer(index)
                    visible: !model.online && model.wakeable
                }
                NavigableMenuItem {
                    text: qsTr("Test Network")
                    onTriggered: {
                        computerModel.testConnectionForComputer(index)
                        testConnectionDialog.open()
                    }
                }
                NavigableMenuItem {
                    text: qsTr("Change OS Icon")
                    onTriggered: {
                        changeOsDialog.pcIndex = index
                        changeOsDialog.currentOverride = model.hostOsOverride
                        changeOsDialog.open()
                    }
                }
                NavigableMenuItem {
                    text: qsTr("Rename PC")
                    onTriggered: {
                        renamePcDialog.pcIndex = index
                        renamePcDialog.originalName = model.name
                        renamePcDialog.open()
                    }
                }
                NavigableMenuItem {
                    text: qsTr("Delete PC")
                    onTriggered: {
                        deletePcDialog.pcIndex = index
                        deletePcDialog.pcName = model.name
                        deletePcDialog.open()
                    }
                }
                NavigableMenuItem {
                    text: qsTr("View Details")
                    onTriggered: {
                        showPcDetailsDialog.pcDetails = model.details
                        showPcDetailsDialog.open()
                    }
                }
            }
        }

        onClicked: {
            if (model.online) {
                if (!model.serverSupported) {
                    errorDialog.text = qsTr("The version of GeForce Experience on %1 is not supported by this build of Moonlight. You must update Moonlight to stream from %1.").arg(model.name)
                    errorDialog.helpText = ""
                    errorDialog.open()
                }
                else if (model.paired) {
                    // go to game view
                    var component = Qt.createComponent("AppView.qml")
                    var appView = component.createObject(stackView, {"computerIndex": index, "objectName": model.name})
                    stackView.push(appView)
                }
                else {
                    var pin = computerModel.generatePinString()

                    // Kick off pairing in the background
                    computerModel.pairComputer(index, pin)

                    // Display the pairing dialog
                    pairDialog.pin = pin
                    pairDialog.open()
                }
            } else if (!model.online) {
                // Using open() here because it may be activated by keyboard
                pcContextMenu.open()
            }
        }

        onPressAndHold: {
            // popup() ensures the menu appears under the mouse cursor
            if (pcContextMenu.popup) {
                pcContextMenu.popup()
            }
            else {
                // Qt 5.9 doesn't have popup()
                pcContextMenu.open()
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton;
            onClicked: {
                parent.pressAndHold()
            }
        }

        Keys.onMenuPressed: {
            // We must use open() here so the menu is positioned on
            // the ItemDelegate and not where the mouse cursor is
            pcContextMenu.open()
        }

        Keys.onDeletePressed: {
            deletePcDialog.pcIndex = index
            deletePcDialog.pcName = model.name
            deletePcDialog.open()
        }
    }

    NavigableDialog {
        id: changeOsDialog
        property int pcIndex: -1
        property string currentOverride: "auto"

        title: ""
        width: Math.min(parent ? parent.width - 48 : 540, 560)
        padding: 20
        standardButtons: Dialog.Cancel

        background: Rectangle {
            radius: 18
            color: "#F211161D"
            border.width: 1
            border.color: "#33FFFFFF"
        }

        ColumnLayout {
            width: parent.width
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Label {
                    text: qsTr("Select Server OS / Distro Icon")
                    font.pixelSize: 18
                    font.bold: true
                    color: "#FFFFFF"
                }

                Label {
                    text: qsTr("Choose Auto-detect or pick a specific operating system or Linux distribution.")
                    font.pixelSize: 12
                    color: "#9CA3AF"
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(osGridFlow.implicitHeight + 8, 360)
                contentWidth: width
                contentHeight: osGridFlow.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {}

                GridLayout {
                    id: osGridFlow
                    width: parent.width - 8
                    columns: 3
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        model: [
                            { key: "auto",     label: qsTr("Auto-detect"), icon: "qrc:/res/desktop_windows-48px.svg", tint: "#26FFFFFF" },
                            { key: "windows",  label: "Windows",           icon: "qrc:/res/os_windows.svg",           tint: "#2600A4EF" },
                            { key: "macos",    label: "macOS",             icon: "qrc:/res/os_macos.svg",             tint: "#26E5E7EB" },
                            { key: "linux",    label: "Linux",             icon: "qrc:/res/os_linux.svg",             tint: "#26F59E0B" },
                            { key: "ubuntu",   label: "Ubuntu",            icon: "qrc:/res/os_ubuntu.svg",            tint: "#26E95420" },
                            { key: "fedora",   label: "Fedora",            icon: "qrc:/res/os_fedora.svg",            tint: "#2651A2DA" },
                            { key: "debian",   label: "Debian",            icon: "qrc:/res/os_debian.svg",            tint: "#26D70A53" },
                            { key: "arch",     label: "Arch Linux",        icon: "qrc:/res/os_arch.svg",              tint: "#261793D1" },
                            { key: "steamos",  label: "SteamOS",           icon: "qrc:/res/os_steamos.svg",           tint: "#261A9FFF" },
                            { key: "bazzite",  label: "Bazzite",           icon: "qrc:/res/os_bazzite.svg",           tint: "#268B5CF6" },
                            { key: "manjaro",  label: "Manjaro",           icon: "qrc:/res/os_manjaro.svg",           tint: "#2635BF5C" },
                            { key: "mint",     label: "Linux Mint",        icon: "qrc:/res/os_mint.svg",              tint: "#2687CF3E" },
                            { key: "popos",    label: "Pop!_OS",           icon: "qrc:/res/os_popos.svg",             tint: "#2648B9C7" },
                            { key: "nixos",    label: "NixOS",             icon: "qrc:/res/os_nixos.svg",             tint: "#265277C3" },
                            { key: "opensuse", label: "openSUSE",          icon: "qrc:/res/os_opensuse.svg",          tint: "#2673BA25" },
                            { key: "cachyos",  label: "CachyOS",           icon: "qrc:/res/os_cachyos.svg",           tint: "#2600D4A8" }
                        ]

                        delegate: AbstractButton {
                            id: osChoiceBtn
                            Layout.fillWidth: true
                            implicitHeight: 54
                            hoverEnabled: true

                            readonly property bool isSelected: changeOsDialog.currentOverride === modelData.key

                            onClicked: {
                                if (changeOsDialog.pcIndex >= 0) {
                                    computerModel.setComputerOs(changeOsDialog.pcIndex, modelData.key)
                                }
                                changeOsDialog.close()
                            }

                            background: Rectangle {
                                radius: 12
                                color: osChoiceBtn.isSelected
                                       ? "#332ECC40"
                                       : (osChoiceBtn.hovered || osChoiceBtn.activeFocus ? "#24FFFFFF" : "#14FFFFFF")
                                border.width: osChoiceBtn.isSelected ? 2 : 1
                                border.color: osChoiceBtn.isSelected
                                              ? "#2ECC40"
                                              : (osChoiceBtn.hovered || osChoiceBtn.activeFocus ? "#55FFFFFF" : "#1FFFFFFF")
                            }

                            contentItem: RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 9
                                    color: modelData.tint

                                    Image {
                                        anchors.centerIn: parent
                                        source: modelData.icon
                                        sourceSize.width: 22
                                        sourceSize.height: 22
                                        width: 22
                                        height: 22
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                }

                                Label {
                                    text: modelData.label
                                    font.pixelSize: 13
                                    font.weight: osChoiceBtn.isSelected ? Font.Bold : Font.Medium
                                    color: "#FFFFFF"
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ErrorMessageDialog {
        id: errorDialog

        // Using Setup-Guide here instead of Troubleshooting because it's likely that users
        // will arrive here by forgetting to enable GameStream or not forwarding ports.
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide"
    }

    NavigableMessageDialog {
        id: pairDialog
        closePolicy: Popup.CloseOnEscape

        // don't allow edits to the rest of the window while open
        property string pin : "0000"
        text:qsTr("Please enter %1 on your host PC. This dialog will close when pairing is completed.").arg(pin)+"\n\n"+
             qsTr("If your host PC is running Sunshine, navigate to the Sunshine web UI to enter the PIN.")
        standardButtons: Dialog.Cancel
        onRejected: {
            // FIXME: We should interrupt pairing here
        }
    }

    NavigableMessageDialog {
        id: deletePcDialog
        // don't allow edits to the rest of the window while open
        property int pcIndex : -1
        property string pcName : ""
        text: qsTr("Are you sure you want to remove '%1'?").arg(pcName)
        standardButtons: Dialog.Yes | Dialog.No

        onAccepted: {
            computerModel.deleteComputer(pcIndex)
        }
    }

    NavigableMessageDialog {
        id: testConnectionDialog
        closePolicy: Popup.CloseOnEscape
        standardButtons: Dialog.Ok

        onAboutToShow: {
            testConnectionDialog.text = qsTr("Moonlight is testing your network connection to determine if any required ports are blocked.") + "\n\n" + qsTr("This may take a few seconds…")
            showSpinner = true
        }

        function connectionTestComplete(result, blockedPorts)
        {
            if (result === -1) {
                text = qsTr("The network test could not be performed because none of Moonlight's connection testing servers were reachable from this PC. Check your Internet connection or try again later.")
                imageSrc = "qrc:/res/baseline-warning-24px.svg"
            }
            else if (result === 0) {
                text = qsTr("This network does not appear to be blocking Moonlight. If you still have trouble connecting, check your PC's firewall settings.") + "\n\n" + qsTr("If you are trying to stream over the Internet, install the Moonlight Internet Hosting Tool on your gaming PC and run the included Internet Streaming Tester to check your gaming PC's Internet connection.")
                imageSrc = "qrc:/res/baseline-check_circle_outline-24px.svg"
            }
            else {
                text = qsTr("Your PC's current network connection seems to be blocking Moonlight. Streaming over the Internet may not work while connected to this network.") + "\n\n" + qsTr("The following network ports were blocked:") + "\n"
                text += blockedPorts
                imageSrc = "qrc:/res/baseline-error_outline-24px.svg"
            }

            // Stop showing the spinner and show the image instead
            showSpinner = false
        }
    }

    NavigableDialog {
        id: renamePcDialog
        property string label: qsTr("Enter the new name for this PC:")
        property string originalName
        property int pcIndex : -1;

        standardButtons: Dialog.Ok | Dialog.Cancel

        onOpened: {
            // Force keyboard focus on the textbox so keyboard navigation works
            editText.forceActiveFocus()
        }

        onClosed: {
            editText.clear()
        }

        onAccepted: {
            if (editText.text) {
                computerModel.renameComputer(pcIndex, editText.text)
            }
        }

        ColumnLayout {
            Label {
                text: renamePcDialog.label
                font.bold: true
            }

            TextField {
                id: editText
                placeholderText: renamePcDialog.originalName
                Layout.fillWidth: true
                focus: true

                Keys.onReturnPressed: {
                    renamePcDialog.accept()
                }

                Keys.onEnterPressed: {
                    renamePcDialog.accept()
                }
            }
        }
    }

    NavigableMessageDialog {
        id: showPcDetailsDialog
        property string pcDetails : "";
        text: showPcDetailsDialog.pcDetails
        imageSrc: "qrc:/res/baseline-help_outline-24px.svg"
        standardButtons: Dialog.Ok
    }

    ScrollBar.vertical: ScrollBar {}
}
