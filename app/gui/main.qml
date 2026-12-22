import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3
import QtQuick.Window 2.2
import QtQuick.Controls.Material 2.2

import ComputerManager 1.0
import AutoUpdateChecker 1.0
import StreamingPreferences 1.0
import SystemProperties 1.0
import SdlGamepadKeyNavigation 1.0

ApplicationWindow {
    property bool pollingActive: false

    // Set by SettingsView to force the back operation to pop all
    // pages except the initial view. This is required when doing
    // a retranslate() because AppView breaks for some reason.
    property bool clearOnBack: false

    id: window
    width: 1280
    height: 600
    color: "#0B0F12"

    Material.accent: "#2ECC40"

    background: AppBackground {
        animationsRunning: window.visible && window.active
    }

    function osIconSource(hostOs) {
        switch (hostOs) {
        case "windows":  return "qrc:/res/os_windows.svg"
        case "macos":    return "qrc:/res/os_macos.svg"
        case "linux":    return "qrc:/res/os_linux.svg"
        case "ubuntu":   return "qrc:/res/os_ubuntu.svg"
        case "fedora":   return "qrc:/res/os_fedora.svg"
        case "debian":   return "qrc:/res/os_debian.svg"
        case "arch":     return "qrc:/res/os_arch.svg"
        case "steamos":  return "qrc:/res/os_steamos.svg"
        case "bazzite":  return "qrc:/res/os_bazzite.svg"
        case "manjaro":  return "qrc:/res/os_manjaro.svg"
        case "mint":     return "qrc:/res/os_mint.svg"
        case "popos":    return "qrc:/res/os_popos.svg"
        case "nixos":    return "qrc:/res/os_nixos.svg"
        case "opensuse": return "qrc:/res/os_opensuse.svg"
        case "cachyos":  return "qrc:/res/os_cachyos.svg"
        default:         return "qrc:/res/desktop_windows-48px.svg"
        }
    }

    function osDisplayName(hostOs) {
        switch (hostOs) {
        case "windows":  return "Windows"
        case "macos":    return "macOS"
        case "linux":    return "Linux"
        case "ubuntu":   return "Ubuntu"
        case "fedora":   return "Fedora"
        case "debian":   return "Debian"
        case "arch":     return "Arch Linux"
        case "steamos":  return "SteamOS"
        case "bazzite":  return "Bazzite"
        case "manjaro":  return "Manjaro"
        case "mint":     return "Linux Mint"
        case "popos":    return "Pop!_OS"
        case "nixos":    return "NixOS"
        case "opensuse": return "openSUSE"
        case "cachyos":  return "CachyOS"
        default:         return qsTr("Host PC")
        }
    }

    function osTintColor(hostOs) {
        switch (hostOs) {
        case "windows":  return "#2600A4EF"
        case "macos":    return "#24E5E7EB"
        case "linux":    return "#26F59E0B"
        case "ubuntu":   return "#2CE95420"
        case "fedora":   return "#2C51A2DA"
        case "debian":   return "#2CD70A53"
        case "arch":     return "#2C1793D1"
        case "steamos":  return "#2C1A9FFF"
        case "bazzite":  return "#2C8B5CF6"
        case "manjaro":  return "#2C35BF5C"
        case "mint":     return "#2C87CF3E"
        case "popos":    return "#2C48B9C7"
        case "nixos":    return "#2C5277C3"
        case "opensuse": return "#2C73BA25"
        case "cachyos":  return "#2C00D4A8"
        default:         return "#1AFFFFFF"
        }
    }

    // This function runs prior to creation of the initial StackView item
    function doEarlyInit() {
        // Keep dark Material styling crisp over transparent/animated backgrounds
        if (SystemProperties.usesMaterial3Theme) {
            Material.background = "#181C22"
        }

        SdlGamepadKeyNavigation.enable()
    }

    Component.onCompleted: {
        // Show the window according to the user's preferences
        if (SystemProperties.hasDesktopEnvironment) {
            if (StreamingPreferences.uiDisplayMode == StreamingPreferences.UI_MAXIMIZED) {
                window.showMaximized()
            }
            else if (StreamingPreferences.uiDisplayMode == StreamingPreferences.UI_FULLSCREEN) {
                window.showFullScreen()
            }
            else {
                window.show()
            }
        } else {
            window.showFullScreen()
        }

        if (isGuiLaunch) {
            // Display any modal dialogs for configuration warnings
            if (StreamingPreferences.configurationWarnings) {
                if (SystemProperties.isWow64) {
                    wow64Dialog.open()
                }

                // Hardware acceleration and unmapped gamepads are checked asynchronously
                SystemProperties.hasHardwareAccelerationChanged.connect(hasHardwareAccelerationChanged)
                SystemProperties.unmappedGamepadsChanged.connect(hasUnmappedGamepadsChanged)
            }

            // We still need to load the remaining properties even if config warnings are disabled,
            // since some of them are used by the SettingsView to enable/disable certain options.
            SystemProperties.startAsyncLoad()
        }
    }

    function hasHardwareAccelerationChanged() {
        if (!SystemProperties.hasHardwareAcceleration && StreamingPreferences.videoDecoderSelection !== StreamingPreferences.VDS_FORCE_SOFTWARE) {
            noHwDecoderDialog.open()
        }
    }

    function hasUnmappedGamepadsChanged() {
        if (SystemProperties.unmappedGamepads) {
            unmappedGamepadDialog.unmappedGamepads = SystemProperties.unmappedGamepads
            unmappedGamepadDialog.open()
        }
    }

    // It would be better to use TextMetrics here, but it always lays out
    // the text slightly more compactly than real Text does in ToolTip,
    // causing unexpected line breaks to be inserted
    Text {
        id: tooltipTextLayoutHelper
        visible: false
        font: ToolTip.toolTip.font
        text: ToolTip.toolTip.text
    }

    // This configures the maximum width of the singleton attached QML ToolTip. If left unconstrained,
    // it will never insert a line break and just extend on forever.
    ToolTip.toolTip.contentWidth: Math.min(tooltipTextLayoutHelper.width, 400)

    function goBack() {
        if (clearOnBack) {
            // Pop all items except the first one
            stackView.pop(null)
            clearOnBack = false
        }
        else {
            stackView.pop()
        }
    }

    StackView {
        id: stackView
        anchors.fill: parent
        focus: true

        Component.onCompleted: {
            // Perform our early initialization before constructing
            // the initial view and pushing it to the StackView
            doEarlyInit()
            push(initialView)
        }

        onCurrentItemChanged: {
            // Ensure focus travels to the next view when going back
            if (currentItem) {
                currentItem.forceActiveFocus()
            }
        }

        Keys.onEscapePressed: {
            if (depth > 1) {
                goBack()
            }
            else {
                quitConfirmationDialog.open()
            }
        }

        Keys.onBackPressed: {
            if (depth > 1) {
                goBack()
            }
            else {
                quitConfirmationDialog.open()
            }
        }

        Keys.onMenuPressed: {
            settingsButton.clicked()
        }

        // This is a keypress we've reserved for letting the
        // SdlGamepadKeyNavigation object tell us to show settings
        // when Menu is consumed by a focused control.
        Keys.onHangupPressed: {
            settingsButton.clicked()
        }
    }

    // This timer keeps us polling for 5 minutes of inactivity
    // to allow the user to work with Moonlight on a second display
    // while dealing with configuration issues. This will ensure
    // machines come online even if the input focus isn't on Moonlight.
    Timer {
        id: inactivityTimer
        interval: 5 * 60000
        onTriggered: {
            if (!active && pollingActive) {
                ComputerManager.stopPollingAsync()
                pollingActive = false
            }
        }
    }

    onVisibleChanged: {
        // Polling is only managed from the window for a normal GUI launch;
        // CLI commands (stream/quit/pair) manage it via the ComputerSeeker.
        if (isGuiLaunch) {
            // When we become invisible while streaming is going on,
            // stop polling immediately.
            if (!visible) {
                inactivityTimer.stop()

                if (pollingActive) {
                    ComputerManager.stopPollingAsync()
                    pollingActive = false
                }
            }
            else if (active) {
                // When we become visible and active again, start polling
                inactivityTimer.stop()

                // Restart polling if it was stopped
                if (!pollingActive) {
                    ComputerManager.startPolling()
                    pollingActive = true
                }
            }
        }

        // Poll for gamepad input only when the window is in focus
        SdlGamepadKeyNavigation.notifyWindowFocus(visible && active)
    }

    onActiveChanged: {
        // Polling is only managed from the window for a normal GUI launch;
        // CLI commands (stream/quit/pair) manage it via the ComputerSeeker.
        if (isGuiLaunch) {
            if (active) {
                // Stop the inactivity timer
                inactivityTimer.stop()

                // Restart polling if it was stopped
                if (!pollingActive) {
                    ComputerManager.startPolling()
                    pollingActive = true
                }
            }
            else {
                // Start the inactivity timer to stop polling
                // if focus does not return within a few minutes.
                inactivityTimer.restart()
            }
        }

        // Poll for gamepad input only when the window is in focus
        SdlGamepadKeyNavigation.notifyWindowFocus(visible && active)
    }

    function navigateTo(url, objectType)
    {
        var existingItem = stackView.find(function(item, index) {
            return item instanceof objectType
        })

        if (existingItem !== null) {
            // Pop to the existing item
            stackView.pop(existingItem)
        }
        else {
            // Create a new item
            stackView.push(url)
        }
    }

    header: ToolBar {
        id: toolBar
        height: 76
        Material.elevation: 0

        background: Item {
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#D90B0E12" }
                    GradientStop { position: 1.0; color: "#660B0E12" }
                }
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: "#1EFFFFFF"
            }
        }

        RowLayout {
            spacing: 12
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.fill: parent

            NavigableToolButton {
                // Only make the button visible if the user has navigated somewhere.
                visible: stackView.depth > 1

                iconSource: "qrc:/res/arrow_left.svg"
                labelText: toolBar.width > 760 ? qsTr("Back") : ""

                onClicked: goBack()

                Keys.onDownPressed: {
                    stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                }
            }

            // Moonlight Evolution Brand
            RowLayout {
                spacing: 12
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.minimumWidth: 0

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.maximumWidth: 38
                    Layout.maximumHeight: 38
                    radius: 11
                    color: "#22107C10"
                    border.width: 1
                    border.color: "#552ECC40"
                    Layout.alignment: Qt.AlignVCenter

                    Image {
                        anchors.centerIn: parent
                        source: "qrc:/res/moonlight.svg"
                        sourceSize.width: 24
                        sourceSize.height: 24
                        width: 24
                        height: 24
                        fillMode: Image.PreserveAspectFit
                    }
                }

                Label {
                    id: titleLabel
                    text: "Moonlight Evolution"
                    font.pixelSize: 20
                    font.bold: true
                    color: "#FFFFFF"
                    elide: Label.ElideRight
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            Label {
                id: versionLabel
                visible: stackView.currentItem instanceof SettingsView
                text: qsTr("Version %1").arg(SystemProperties.versionString)
                font.pointSize: 11
                color: "#9CA3AF"
                horizontalAlignment: Qt.AlignRight
                verticalAlignment: Qt.AlignVCenter
                Layout.rightMargin: 4
            }

            // Xbox-style Action Pill Dock (Add PC, Guide/Help, Settings)
            Rectangle {
                id: xboxActionDock
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: actionDockRow.implicitWidth + 12
                implicitHeight: 52
                radius: 26
                color: "#800E1218"
                border.width: 1
                border.color: "#22FFFFFF"

                RowLayout {
                    id: actionDockRow
                    anchors.centerIn: parent
                    spacing: 8

                    NavigableToolButton {
                        id: discordButton
                        visible: SystemProperties.hasBrowser &&
                                 stackView.currentItem instanceof SettingsView

                        iconSource: "qrc:/res/discord.svg"
                        labelText: toolBar.width > 820 ? "Discord" : ""

                        ToolTip.delay: 1000
                        ToolTip.timeout: 3000
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Join our community on Discord")

                        onClicked: Qt.openUrlExternally("https://moonlight-stream.org/discord");

                        Keys.onDownPressed: {
                            stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                        }
                    }

                    NavigableToolButton {
                        id: addPcButton
                        visible: stackView.currentItem instanceof PcView
                        primaryAccent: true

                        iconSource: "qrc:/res/ic_add_to_queue_white_48px.svg"
                        labelText: toolBar.width > 620 ? qsTr("Add PC") : ""

                        ToolTip.delay: 1000
                        ToolTip.timeout: 3000
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Add PC manually") + (newPcShortcut.nativeText ? (" ("+newPcShortcut.nativeText+")") : "")

                        Shortcut {
                            id: newPcShortcut
                            sequence: StandardKey.New
                            onActivated: addPcButton.clicked()
                        }

                        onClicked: {
                            addPcDialog.open()
                        }

                        Keys.onDownPressed: {
                            stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                        }
                    }

                    NavigableToolButton {
                        id: helpButton
                        visible: SystemProperties.hasBrowser

                        iconSource: "qrc:/res/question_mark.svg"
                        labelText: toolBar.width > 620 ? qsTr("Help") : ""

                        ToolTip.delay: 1000
                        ToolTip.timeout: 3000
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Help") + (helpShortcut.nativeText ? (" ("+helpShortcut.nativeText+")") : "")

                        Shortcut {
                            id: helpShortcut
                            sequence: StandardKey.HelpContents
                            onActivated: helpButton.clicked()
                        }

                        onClicked: Qt.openUrlExternally("https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide");

                        Keys.onDownPressed: {
                            stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                        }
                    }

                    NavigableToolButton {
                        property string browserUrl: ""

                        id: updateButton
                        blueAccent: true

                        iconSource: "qrc:/res/update.svg"
                        labelText: toolBar.width > 620 ? qsTr("Update") : ""

                        ToolTip.delay: 800
                        ToolTip.timeout: 3000
                        ToolTip.visible: hovered
                        ToolTip.text: AutoUpdateChecker.updateAvailable
                                      ? qsTr("Update available for Moonlight: Version %1").arg(AutoUpdateChecker.latestVersion)
                                      : qsTr("Check for updates on GitHub (evo)")

                        visible: true

                        onClicked: {
                            if (!AutoUpdateChecker.updateAvailable && !AutoUpdateChecker.checking) {
                                AutoUpdateChecker.checkForUpdates()
                            }
                            window.openUpdateDialog()
                        }

                        function updateAvailable(version, url)
                        {
                            updateButton.browserUrl = url
                        }

                        Component.onCompleted: {
                            AutoUpdateChecker.onUpdateAvailable.connect(updateAvailable)
                            AutoUpdateChecker.start()
                        }

                        Keys.onDownPressed: {
                            stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                        }
                    }

                    NavigableToolButton {
                        // TODO: Implement gamepad mapping then unhide this button
                        visible: false

                        ToolTip.delay: 1000
                        ToolTip.timeout: 3000
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Gamepad Mapper")

                        iconSource: "qrc:/res/ic_videogame_asset_white_48px.svg"

                        onClicked: navigateTo("qrc:/gui/GamepadMapper.qml", GamepadMapper)

                        Keys.onDownPressed: {
                            stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                        }
                    }

                    NavigableToolButton {
                        id: settingsButton

                        iconSource: "qrc:/res/settings.svg"
                        labelText: toolBar.width > 620 ? qsTr("Settings") : ""

                        onClicked: navigateTo("qrc:/gui/SettingsView.qml", SettingsView)

                        Keys.onDownPressed: {
                            stackView.currentItem.forceActiveFocus(Qt.TabFocus)
                        }

                        Shortcut {
                            id: settingsShortcut
                            sequence: StandardKey.Preferences
                            onActivated: settingsButton.clicked()
                        }

                        ToolTip.delay: 1000
                        ToolTip.timeout: 3000
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Settings") + (settingsShortcut.nativeText ? (" ("+settingsShortcut.nativeText+")") : "")
                    }
                }
            }
        }
    }

    ErrorMessageDialog {
        id: noHwDecoderDialog
        text: qsTr("No functioning hardware accelerated video decoder was detected by Moonlight. " +
                   "Your streaming performance may be severely degraded in this configuration.")
        helpText: qsTr("Click the Help button for more information on solving this problem.")
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Fixing-Hardware-Decoding-Problems"
    }

    function openUpdateDialog() {
        updateDialog.open()
    }

    NavigableMessageDialog {
        id: wow64Dialog
        standardButtons: Dialog.Ok | Dialog.Cancel
        text: qsTr("This version of Moonlight isn't optimized for your PC. Please download the '%1' version of Moonlight for the best streaming performance.").arg(SystemProperties.friendlyNativeArchName)
        onAccepted: {
            Qt.openUrlExternally("https://github.com/Playragnarok/moonlight-qt/releases");
        }
    }

    NavigableDialog {
        id: updateDialog
        width: Math.min(parent ? parent.width - 48 : 540, 560)
        padding: 0
        standardButtons: Dialog.NoButton
        closePolicy: AutoUpdateChecker.downloading || AutoUpdateChecker.installing
                     ? Popup.NoAutoClose
                     : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

        background: Rectangle {
            radius: 18
            color: "#F510151C"
            border.width: 1
            border.color: "#33FFFFFF"
        }

        contentItem: ColumnLayout {
            width: updateDialog.width
            spacing: 0

            // Header
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 16
                Layout.topMargin: 18
                Layout.bottomMargin: 14
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 12
                    color: "#222ECC40"
                    border.width: 1
                    border.color: "#552ECC40"

                    Image {
                        anchors.centerIn: parent
                        source: "qrc:/res/update.svg"
                        sourceSize.width: 22
                        sourceSize.height: 22
                        width: 22
                        height: 22
                        fillMode: Image.PreserveAspectFit
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        text: AutoUpdateChecker.updateAvailable
                              ? qsTr("Update Available")
                              : qsTr("Software Update")
                        font.pixelSize: 18
                        font.bold: true
                        color: "#FFFFFF"
                    }
                    Label {
                        text: "Playragnarok/moonlight-qt • evo • " + AutoUpdateChecker.platformLabel
                        font.pixelSize: 11
                        color: "#9CA3AF"
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                AbstractButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    enabled: !AutoUpdateChecker.downloading && !AutoUpdateChecker.installing
                    hoverEnabled: true
                    onClicked: updateDialog.close()

                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? "#28FFFFFF" : "transparent"
                    }
                    contentItem: Label {
                        text: "×"
                        font.pixelSize: 20
                        font.weight: Font.Medium
                        color: parent.enabled ? "#D1D5DB" : "#4B5563"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.bottomMargin: 20
                spacing: 12

                // Version comparison pill card
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: versionSummaryRow.implicitHeight + 22
                    radius: 12
                    color: "#12FFFFFF"
                    border.width: 1
                    border.color: "#1FFFFFFF"

                    RowLayout {
                        id: versionSummaryRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        ColumnLayout {
                            spacing: 2
                            Label {
                                text: qsTr("INSTALLED")
                                font.pixelSize: 9
                                font.bold: true
                                color: "#9CA3AF"
                            }
                            Label {
                                text: "v" + AutoUpdateChecker.currentVersion
                                font.pixelSize: 15
                                font.bold: true
                                color: "#E5E7EB"
                            }
                        }

                        Label {
                            visible: AutoUpdateChecker.updateAvailable && AutoUpdateChecker.latestVersion.length > 0
                            text: "→"
                            font.pixelSize: 16
                            font.bold: true
                            color: "#4ADE80"
                        }

                        ColumnLayout {
                            visible: AutoUpdateChecker.updateAvailable && AutoUpdateChecker.latestVersion.length > 0
                            spacing: 2
                            Label {
                                text: qsTr("LATEST ON GITHUB")
                                font.pixelSize: 9
                                font.bold: true
                                color: "#86EFAC"
                            }
                            Label {
                                text: "v" + AutoUpdateChecker.latestVersion
                                font.pixelSize: 15
                                font.bold: true
                                color: "#4ADE80"
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            visible: AutoUpdateChecker.assetSize > 0
                            radius: 8
                            color: "#1F2ECC40"
                            border.width: 1
                            border.color: "#552ECC40"
                            implicitWidth: sizeBadgeLbl.implicitWidth + 14
                            implicitHeight: 24

                            Label {
                                id: sizeBadgeLbl
                                anchors.centerIn: parent
                                text: AutoUpdateChecker.formatBytes(AutoUpdateChecker.assetSize)
                                font.pixelSize: 11
                                font.bold: true
                                color: "#86EFAC"
                            }
                        }
                    }
                }

                // Target package info
                Label {
                    visible: AutoUpdateChecker.assetFileName.length > 0
                    Layout.fillWidth: true
                    text: qsTr("Package: %1").arg(AutoUpdateChecker.assetFileName)
                    font.pixelSize: 11
                    font.family: "monospace"
                    color: "#CBD5E1"
                    elide: Text.ElideMiddle
                }

                // Release notes box
                Rectangle {
                    visible: AutoUpdateChecker.releaseNotes.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 140
                    radius: 12
                    color: "#0CFFFFFF"
                    border.width: 1
                    border.color: "#1FFFFFFF"
                    clip: true

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 12
                        contentWidth: width
                        contentHeight: releaseNotesLabel.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ScrollBar.vertical: ScrollBar {}

                        Label {
                            id: releaseNotesLabel
                            width: parent.width
                            text: AutoUpdateChecker.releaseNotes
                            font.pixelSize: 12
                            color: "#D1D5DB"
                            wrapMode: Text.Wrap
                        }
                    }
                }

                // Status / error message
                Label {
                    Layout.fillWidth: true
                    text: AutoUpdateChecker.statusMessage
                    visible: text.length > 0
                    font.pixelSize: 12
                    color: AutoUpdateChecker.errorMessage.length > 0 ? "#F87171" : "#9CA3AF"
                    wrapMode: Text.Wrap
                }

                // Live download progress bar
                ColumnLayout {
                    visible: AutoUpdateChecker.downloading || AutoUpdateChecker.installing
                    Layout.fillWidth: true
                    spacing: 5

                    Rectangle {
                        Layout.fillWidth: true
                        height: 8
                        radius: 4
                        color: "#22FFFFFF"
                        clip: true

                        Rectangle {
                            height: parent.height
                            radius: 4
                            width: AutoUpdateChecker.installing
                                   ? parent.width
                                   : parent.width * AutoUpdateChecker.downloadProgress
                            color: "#2ECC40"

                            Behavior on width {
                                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            text: AutoUpdateChecker.installing
                                  ? qsTr("Installing update and restarting...")
                                  : qsTr("%1%").arg(Math.round(AutoUpdateChecker.downloadProgress * 100))
                            font.pixelSize: 11
                            font.bold: true
                            color: "#86EFAC"
                        }
                        Item { Layout.fillWidth: true }
                        Label {
                            visible: AutoUpdateChecker.downloading && AutoUpdateChecker.bytesTotal > 0
                            text: AutoUpdateChecker.formatBytes(AutoUpdateChecker.bytesReceived)
                                  + " / " + AutoUpdateChecker.formatBytes(AutoUpdateChecker.bytesTotal)
                            font.pixelSize: 11
                            color: "#9CA3AF"
                        }
                    }
                }

                // Actions row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    AbstractButton {
                        id: openGitHubBtn
                        visible: SystemProperties.hasBrowser
                        enabled: !AutoUpdateChecker.installing
                        implicitWidth: openGitHubLbl.implicitWidth + 24
                        implicitHeight: 36
                        hoverEnabled: true
                        onClicked: Qt.openUrlExternally(AutoUpdateChecker.releaseUrl.length > 0 ? AutoUpdateChecker.releaseUrl : AutoUpdateChecker.repoUrl)

                        background: Rectangle {
                            radius: 9
                            color: openGitHubBtn.hovered ? "#28FFFFFF" : "#14FFFFFF"
                            border.width: 1
                            border.color: "#26FFFFFF"
                        }
                        contentItem: Label {
                            id: openGitHubLbl
                            text: qsTr("Open GitHub")
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: "#E5E7EB"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    Item { Layout.fillWidth: true }

                    AbstractButton {
                        id: updateCloseBtn
                        enabled: !AutoUpdateChecker.installing
                        implicitWidth: updateCloseLbl.implicitWidth + 26
                        implicitHeight: 36
                        hoverEnabled: true
                        onClicked: {
                            if (AutoUpdateChecker.downloading) {
                                AutoUpdateChecker.cancelDownload()
                            } else {
                                updateDialog.close()
                            }
                        }

                        background: Rectangle {
                            radius: 9
                            color: updateCloseBtn.hovered ? "#28FFFFFF" : "#18FFFFFF"
                            border.width: 1
                            border.color: "#26FFFFFF"
                        }
                        contentItem: Label {
                            id: updateCloseLbl
                            text: AutoUpdateChecker.downloading ? qsTr("Cancel") : qsTr("Later")
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: "#E5E7EB"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    AbstractButton {
                        id: installUpdateBtn
                        visible: AutoUpdateChecker.updateAvailable && AutoUpdateChecker.canSelfInstall
                        enabled: !AutoUpdateChecker.downloading && !AutoUpdateChecker.installing
                        implicitWidth: installUpdateLbl.implicitWidth + 28
                        implicitHeight: 36
                        hoverEnabled: true
                        onClicked: AutoUpdateChecker.downloadAndInstall()

                        background: Rectangle {
                            radius: 9
                            color: !installUpdateBtn.enabled ? "#332ECC40" : (installUpdateBtn.hovered ? "#2ECC40" : "#1D9B35")
                            border.width: 1
                            border.color: installUpdateBtn.enabled ? "#662ECC40" : "#33FFFFFF"
                        }
                        contentItem: Label {
                            id: installUpdateLbl
                            text: AutoUpdateChecker.installing
                                  ? qsTr("Installing...")
                                  : (AutoUpdateChecker.downloading ? qsTr("Downloading...") : qsTr("Update & Restart"))
                            font.pixelSize: 12
                            font.bold: true
                            color: "#FFFFFF"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }

    ErrorMessageDialog {
        id: unmappedGamepadDialog
        property string unmappedGamepads : ""
        text: qsTr("Moonlight detected gamepads without a mapping:") + "\n" + unmappedGamepads
        helpTextSeparator: "\n\n"
        helpText: qsTr("Click the Help button for information on how to map your gamepads.")
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Gamepad-Mapping"
    }

    // This dialog appears when quitting via keyboard or gamepad button
    NavigableMessageDialog {
        id: quitConfirmationDialog
        standardButtons: Dialog.Yes | Dialog.No
        text: qsTr("Are you sure you want to quit?")
        // For keyboard/gamepad navigation
        onAccepted: Qt.quit()
    }

    // HACK: This belongs in StreamSegue but keeping a dialog around after the parent
    // dies can trigger bugs in Qt 5.12 that cause the app to crash. For now, we will
    // host this dialog in a QML component that is never destroyed.
    //
    // To repro: Start a stream, cut the network connection to trigger the "Connection
    // terminated" dialog, wait until the app grid times out back to the PC grid, then
    // try to dismiss the dialog.
    ErrorMessageDialog {
        id: streamSegueErrorDialog

        property bool quitAfter: false

        onClosed: {
            if (quitAfter) {
                Qt.quit()
            }

            // StreamSegue assumes its dialog will be re-created each time we
            // start streaming, so fake it by wiping out the text each time.
            text = ""
        }
    }

    NavigableDialog {
        id: addPcDialog
        property int currentTab: 0 // 0 = Auto Detect, 1 = Manual IP
        property int scannedCount: 0
        property int totalCount: 0
        property string activeNetworksLabel: ""
        property bool hasFinishedScan: false
        property string label: qsTr("Enter the IP address of your host PC:")

        width: Math.min(parent ? parent.width - 48 : 580, 620)
        padding: 0
        standardButtons: Dialog.NoButton
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 18
            color: "#F510151C"
            border.width: 1
            border.color: "#33FFFFFF"
        }

        ListModel {
            id: discoveredHostsModel
        }

        Connections {
            target: ComputerManager

            function onScanProgressChanged(scanned, total, networksLabel) {
                addPcDialog.scannedCount = scanned
                addPcDialog.totalCount = total
                addPcDialog.activeNetworksLabel = networksLabel
            }

            function onHostDiscovered(name, address, hostOs, networkType, alreadyAdded) {
                // Avoid duplicate rows by IP
                for (var i = 0; i < discoveredHostsModel.count; i++) {
                    if (discoveredHostsModel.get(i).address === address) {
                        discoveredHostsModel.setProperty(i, "name", name)
                        discoveredHostsModel.setProperty(i, "hostOs", hostOs)
                        discoveredHostsModel.setProperty(i, "networkType", networkType)
                        discoveredHostsModel.setProperty(i, "alreadyAdded", alreadyAdded)
                        return
                    }
                }
                discoveredHostsModel.append({
                    "name": name,
                    "address": address,
                    "hostOs": hostOs,
                    "networkType": networkType,
                    "alreadyAdded": alreadyAdded,
                    "adding": false
                })
            }

            function onNetworkScanFinished(foundCount) {
                addPcDialog.hasFinishedScan = true
            }
        }

        function startAutoScan() {
            discoveredHostsModel.clear()
            scannedCount = 0
            totalCount = 0
            hasFinishedScan = false
            ComputerManager.startNetworkScan()
        }

        function networkBadgeColor(netType) {
            if (netType === "VPN") return "#338B5CF6"
            if (netType === "Wi-Fi") return "#3306B6D4"
            return "#332ECC40"
        }

        function networkBadgeBorder(netType) {
            if (netType === "VPN") return "#88A78BFA"
            if (netType === "Wi-Fi") return "#8822D3EE"
            return "#882ECC40"
        }

        function networkBadgeText(netType) {
            if (netType === "VPN") return "#DDD6FE"
            if (netType === "Wi-Fi") return "#A5F3FC"
            return "#86EFAC"
        }

        onOpened: {
            currentTab = 0
            startAutoScan()
        }

        onClosed: {
            ComputerManager.stopNetworkScan()
            editText.clear()
        }

        onAccepted: {
            if (currentTab === 1 && editText.text.trim().length > 0) {
                ComputerManager.addNewHostManually(editText.text.trim())
            }
        }

        contentItem: ColumnLayout {
            id: addPcContent
            width: addPcDialog.width
            spacing: 0

            // Header bar
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 16
                Layout.topMargin: 18
                Layout.bottomMargin: 14
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: 11
                    color: "#22107C10"
                    border.width: 1
                    border.color: "#552ECC40"

                    Image {
                        anchors.centerIn: parent
                        source: "qrc:/res/ic_radar.svg"
                        sourceSize.width: 22
                        sourceSize.height: 22
                        width: 22
                        height: 22
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Label {
                        text: qsTr("Add Host PC")
                        font.pixelSize: 18
                        font.bold: true
                        color: "#FFFFFF"
                    }
                    Label {
                        text: qsTr("Scan your LAN, Wi-Fi, or VPN automatically or enter an IP address.")
                        font.pixelSize: 12
                        color: "#9CA3AF"
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                AbstractButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    hoverEnabled: true
                    onClicked: addPcDialog.close()

                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? "#28FFFFFF" : "transparent"
                    }
                    contentItem: Label {
                        text: "×"
                        font.pixelSize: 20
                        font.weight: Font.Medium
                        color: "#D1D5DB"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            // Segmented Tab Switcher
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.bottomMargin: 14
                implicitHeight: 42
                radius: 11
                color: "#14FFFFFF"
                border.width: 1
                border.color: "#1FFFFFFF"

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4

                    AbstractButton {
                        id: autoTabBtn
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        hoverEnabled: true
                        onClicked: {
                            addPcDialog.currentTab = 0
                            if (!ComputerManager.isScanningNetwork && discoveredHostsModel.count === 0) {
                                addPcDialog.startAutoScan()
                            }
                        }

                        background: Rectangle {
                            radius: 8
                            color: addPcDialog.currentTab === 0 ? "#CC107C10" : (autoTabBtn.hovered ? "#1AFFFFFF" : "transparent")
                            border.width: addPcDialog.currentTab === 0 ? 1 : 0
                            border.color: "#662ECC40"
                        }

                        contentItem: RowLayout {
                            spacing: 7
                            Item { Layout.fillWidth: true }
                            Image {
                                source: "qrc:/res/ic_radar.svg"
                                sourceSize.width: 16
                                sourceSize.height: 16
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                            }
                            Label {
                                text: qsTr("Auto Detect")
                                font.pixelSize: 13
                                font.weight: addPcDialog.currentTab === 0 ? Font.Bold : Font.Medium
                                color: addPcDialog.currentTab === 0 ? "#FFFFFF" : "#CBD5E1"
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }

                    AbstractButton {
                        id: manualTabBtn
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        hoverEnabled: true
                        onClicked: {
                            addPcDialog.currentTab = 1
                            editText.forceActiveFocus()
                        }

                        background: Rectangle {
                            radius: 8
                            color: addPcDialog.currentTab === 1 ? "#CC107C10" : (manualTabBtn.hovered ? "#1AFFFFFF" : "transparent")
                            border.width: addPcDialog.currentTab === 1 ? 1 : 0
                            border.color: "#662ECC40"
                        }

                        contentItem: RowLayout {
                            spacing: 7
                            Item { Layout.fillWidth: true }
                            Image {
                                source: "qrc:/res/ic_add_to_queue_white_48px.svg"
                                sourceSize.width: 16
                                sourceSize.height: 16
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                            }
                            Label {
                                text: qsTr("Manual IP")
                                font.pixelSize: 13
                                font.weight: addPcDialog.currentTab === 1 ? Font.Bold : Font.Medium
                                color: addPcDialog.currentTab === 1 ? "#FFFFFF" : "#CBD5E1"
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // Tab 0: Auto Detect Panel
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.bottomMargin: 18
                spacing: 12
                visible: addPcDialog.currentTab === 0

                // Scan status & controls bar
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: scanStatusCol.implicitHeight + 20
                    radius: 12
                    color: "#12FFFFFF"
                    border.width: 1
                    border.color: "#1FFFFFFF"

                    ColumnLayout {
                        id: scanStatusCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            BusyIndicator {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                visible: ComputerManager.isScanningNetwork
                                running: visible
                            }

                            Rectangle {
                                Layout.preferredWidth: 9
                                Layout.preferredHeight: 9
                                radius: 4.5
                                visible: !ComputerManager.isScanningNetwork
                                color: discoveredHostsModel.count > 0 ? "#2ECC40" : "#6B7280"
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Label {
                                    text: ComputerManager.isScanningNetwork
                                          ? qsTr("Scanning network... (%1/%2)").arg(addPcDialog.scannedCount).arg(addPcDialog.totalCount)
                                          : qsTr("Scan complete • %1 host(s) found").arg(discoveredHostsModel.count)
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: "#F3F4F6"
                                }

                                Label {
                                    visible: addPcDialog.activeNetworksLabel.length > 0
                                    text: qsTr("Networks: %1").arg(addPcDialog.activeNetworksLabel)
                                    font.pixelSize: 11
                                    color: "#9CA3AF"
                                }
                            }

                            AbstractButton {
                                id: scanActionBtn
                                implicitWidth: scanActionLabel.implicitWidth + 24
                                implicitHeight: 32
                                hoverEnabled: true
                                onClicked: {
                                    if (ComputerManager.isScanningNetwork) {
                                        ComputerManager.stopNetworkScan()
                                    } else {
                                        addPcDialog.startAutoScan()
                                    }
                                }

                                background: Rectangle {
                                    radius: 9
                                    color: ComputerManager.isScanningNetwork
                                           ? (scanActionBtn.hovered ? "#44EF4444" : "#26EF4444")
                                           : (scanActionBtn.hovered ? "#442ECC40" : "#262ECC40")
                                    border.width: 1
                                    border.color: ComputerManager.isScanningNetwork ? "#66EF4444" : "#662ECC40"
                                }

                                contentItem: Label {
                                    id: scanActionLabel
                                    text: ComputerManager.isScanningNetwork ? qsTr("Stop") : qsTr("Rescan")
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: "#FFFFFF"
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }

                        // Thin smooth progress bar
                        Rectangle {
                            Layout.fillWidth: true
                            height: 4
                            radius: 2
                            color: "#22FFFFFF"
                            visible: ComputerManager.isScanningNetwork || addPcDialog.totalCount > 0

                            Rectangle {
                                height: parent.height
                                radius: 2
                                width: addPcDialog.totalCount > 0
                                       ? parent.width * Math.min(1.0, addPcDialog.scannedCount / addPcDialog.totalCount)
                                       : (ComputerManager.isScanningNetwork ? parent.width * 0.15 : 0)
                                color: "#2ECC40"

                                Behavior on width {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }
                            }
                        }
                    }
                }

                // Discovered hosts list
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 260
                    radius: 12
                    color: "#0AFFFFFF"
                    border.width: 1
                    border.color: "#1FFFFFFF"
                    clip: true

                    ListView {
                        id: discoveredListView
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8
                        model: discoveredHostsModel
                        clip: true

                        ScrollBar.vertical: ScrollBar {}

                        delegate: Rectangle {
                            id: discoveredRow
                            width: discoveredListView.width
                            height: 68
                            radius: 12
                            color: rowHover.containsMouse ? "#1E2631" : "#141A22"
                            border.width: 1
                            border.color: rowHover.containsMouse ? "#552ECC40" : "#1FFFFFFF"

                            MouseArea {
                                id: rowHover
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 12

                                // OS / Distro icon tile
                                Rectangle {
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 44
                                    radius: 12
                                    color: window.osTintColor(model.hostOs)
                                    border.width: 1
                                    border.color: "#22FFFFFF"

                                    Image {
                                        anchors.centerIn: parent
                                        source: window.osIconSource(model.hostOs)
                                        sourceSize.width: 28
                                        sourceSize.height: 28
                                        width: 28
                                        height: 28
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                }

                                // Host name + IP + OS label + Network badge
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Label {
                                            text: model.name
                                            font.pixelSize: 14
                                            font.bold: true
                                            color: "#FFFFFF"
                                            elide: Text.ElideRight
                                            Layout.maximumWidth: 220
                                        }

                                        Rectangle {
                                            radius: 6
                                            color: addPcDialog.networkBadgeColor(model.networkType)
                                            border.width: 1
                                            border.color: addPcDialog.networkBadgeBorder(model.networkType)
                                            implicitWidth: netTypeLbl.implicitWidth + 12
                                            implicitHeight: 19

                                            Label {
                                                id: netTypeLbl
                                                anchors.centerIn: parent
                                                text: model.networkType
                                                font.pixelSize: 10
                                                font.bold: true
                                                color: addPcDialog.networkBadgeText(model.networkType)
                                            }
                                        }
                                    }

                                    RowLayout {
                                        spacing: 8

                                        Label {
                                            text: model.address
                                            font.pixelSize: 12
                                            font.family: "monospace"
                                            color: "#9CA3AF"
                                        }

                                        Label {
                                            text: "• " + window.osDisplayName(model.hostOs)
                                            font.pixelSize: 11
                                            color: "#6B7280"
                                        }
                                    }
                                }

                                // Add / Added button
                                AbstractButton {
                                    id: addHostBtn
                                    implicitWidth: model.alreadyAdded ? 82 : 108
                                    implicitHeight: 34
                                    enabled: !model.alreadyAdded && !model.adding
                                    hoverEnabled: true

                                    onClicked: {
                                        discoveredHostsModel.setProperty(index, "adding", true)
                                        ComputerManager.addNewHostManually(model.address)
                                        discoveredHostsModel.setProperty(index, "alreadyAdded", true)
                                        discoveredHostsModel.setProperty(index, "adding", false)
                                    }

                                    background: Rectangle {
                                        radius: 9
                                        color: model.alreadyAdded
                                               ? "#22FFFFFF"
                                               : (addHostBtn.hovered ? "#2ECC40" : "#1D9B35")
                                        border.width: 1
                                        border.color: model.alreadyAdded ? "#33FFFFFF" : "#662ECC40"
                                    }

                                    contentItem: Label {
                                        text: model.alreadyAdded ? qsTr("Added") : qsTr("+ Add")
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: model.alreadyAdded ? "#9CA3AF" : "#FFFFFF"
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                }
                            }
                        }
                    }

                    // Empty state inside discovered list
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 40
                        spacing: 6
                        visible: discoveredHostsModel.count === 0

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: ComputerManager.isScanningNetwork
                                  ? qsTr("Searching LAN, Wi-Fi, and VPN hosts...")
                                  : qsTr("No Sunshine / GameStream hosts found yet")
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: "#D1D5DB"
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.fillWidth: true
                            text: qsTr("Make sure Sunshine or GeForce Experience is running on your host PC, or switch to 'Manual IP'.")
                            font.pixelSize: 12
                            color: "#6B7280"
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Item { Layout.fillWidth: true }

                    AbstractButton {
                        id: closeAutoBtn
                        implicitWidth: 96
                        implicitHeight: 36
                        hoverEnabled: true
                        onClicked: addPcDialog.close()

                        background: Rectangle {
                            radius: 9
                            color: closeAutoBtn.hovered ? "#28FFFFFF" : "#18FFFFFF"
                            border.width: 1
                            border.color: "#26FFFFFF"
                        }

                        contentItem: Label {
                            text: qsTr("Close")
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: "#E5E7EB"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            // Tab 1: Manual IP Panel
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.bottomMargin: 20
                spacing: 14
                visible: addPcDialog.currentTab === 1

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        text: addPcDialog.label
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: "#F3F4F6"
                    }

                    Rectangle {
                        id: manualInputBox
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: 11
                        color: "#181E27"
                        border.width: editText.activeFocus ? 2 : 1
                        border.color: editText.activeFocus ? "#2ECC40" : "#33FFFFFF"
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onClicked: editText.forceActiveFocus()
                        }

                        Label {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: "192.168.1.100  /  100.x.x.x  /  host.local"
                            font.pixelSize: 13
                            color: "#6B7280"
                            elide: Text.ElideRight
                            visible: editText.text.length === 0
                        }

                        TextInput {
                            id: editText
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            height: contentHeight
                            font.pixelSize: 14
                            color: "#FFFFFF"
                            selectionColor: "#662ECC40"
                            selectedTextColor: "#FFFFFF"
                            selectByMouse: true
                            clip: true
                            focus: addPcDialog.currentTab === 1

                            function clear() {
                                text = ""
                            }

                            Keys.onReturnPressed: {
                                addPcDialog.accept()
                                addPcDialog.close()
                            }

                            Keys.onEnterPressed: {
                                addPcDialog.accept()
                                addPcDialog.close()
                            }
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        text: qsTr("Supports IPv4, IPv6, hostname, or IP:port")
                        font.pixelSize: 12
                        color: "#9CA3AF"
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Item { Layout.fillWidth: true }

                    AbstractButton {
                        id: cancelManualBtn
                        implicitWidth: 96
                        implicitHeight: 38
                        hoverEnabled: true
                        onClicked: addPcDialog.close()

                        background: Rectangle {
                            radius: 9
                            color: cancelManualBtn.hovered ? "#28FFFFFF" : "#18FFFFFF"
                            border.width: 1
                            border.color: "#26FFFFFF"
                        }

                        contentItem: Label {
                            text: qsTr("Cancel")
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: "#E5E7EB"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    AbstractButton {
                        id: submitManualBtn
                        implicitWidth: 120
                        implicitHeight: 38
                        enabled: editText.text.trim().length > 0
                        hoverEnabled: true
                        onClicked: {
                            addPcDialog.accept()
                            addPcDialog.close()
                        }

                        background: Rectangle {
                            radius: 9
                            color: !submitManualBtn.enabled ? "#222ECC40" : (submitManualBtn.hovered ? "#2ECC40" : "#1D9B35")
                            border.width: 1
                            border.color: submitManualBtn.enabled ? "#662ECC40" : "#22FFFFFF"
                        }

                        contentItem: Label {
                            text: qsTr("Connect")
                            font.pixelSize: 13
                            font.bold: true
                            color: submitManualBtn.enabled ? "#FFFFFF" : "#6B7280"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }
}
