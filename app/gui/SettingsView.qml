import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.2
import QtQuick.Window 2.2

import StreamingPreferences 1.0
import ComputerManager 1.0
import AutoUpdateChecker 1.0
import SdlGamepadKeyNavigation 1.0
import SystemProperties 1.0

Item {
    id: settingsPage
    objectName: qsTr("Settings")

    signal languageChanged()

    property int activeCategory: 0
    property var bgFileDialog: null

    readonly property var categories: [
        { id: 0, title: qsTr("Video & Display"),    subtitle: qsTr("Resolution, FPS, bitrate, HDR"),         icon: "qrc:/res/ic_set_video.svg" },
        { id: 1, title: qsTr("Audio"),              subtitle: qsTr("Channels & host muting"),                icon: "qrc:/res/ic_set_audio.svg" },
        { id: 2, title: qsTr("Host & Streaming"),   subtitle: qsTr("Game optimizations & overlay"),          icon: "qrc:/res/ic_set_host.svg" },
        { id: 3, title: qsTr("Input & Gamepad"),    subtitle: qsTr("Mouse, keyboard & controllers"),         icon: "qrc:/res/ic_videogame_asset_white_48px.svg" },
        { id: 4, title: qsTr("Appearance & UI"),    subtitle: qsTr("Language, theme & warnings"),            icon: "qrc:/res/ic_set_ui.svg" },
        { id: 5, title: qsTr("Advanced & Network"), subtitle: qsTr("Decoder, codec, renderer & discovery"),  icon: "qrc:/res/ic_set_advanced.svg" }
    ]

    function openBackgroundFileDialog() {
        if (!bgFileDialog) {
            var qmlQt6 = 'import QtQuick 2.9; import QtQuick.Dialogs; FileDialog { ' +
                         'title: qsTr("Select Background Image or Animated GIF/WebP"); ' +
                         'nameFilters: ["Images & Animated (*.png *.jpg *.jpeg *.gif *.webp *.bmp *.svg)", "Animated (*.gif *.webp)", "All files (*)"]; ' +
                         '}';
            try {
                bgFileDialog = Qt.createQmlObject(qmlQt6, settingsPage, 'bgFileDialogQt6');
                bgFileDialog.accepted.connect(function() {
                    var chosen = bgFileDialog.selectedFile ? bgFileDialog.selectedFile.toString() : "";
                    if (chosen) {
                        StreamingPreferences.backgroundSource = StreamingPreferences.normalizeBackgroundSource(chosen);
                        StreamingPreferences.backgroundType = StreamingPreferences.BG_CUSTOM_IMAGE;
                    }
                });
            } catch (e) {
                var qmlLabs = 'import QtQuick 2.9; import Qt.labs.platform 1.1; FileDialog { ' +
                              'title: qsTr("Select Background Image or Animated GIF/WebP"); ' +
                              'nameFilters: ["Images & Animated (*.png *.jpg *.jpeg *.gif *.webp *.bmp *.svg)", "Animated (*.gif *.webp)", "All files (*)"]; ' +
                              '}';
                bgFileDialog = Qt.createQmlObject(qmlLabs, settingsPage, 'bgFileDialogLabs');
                bgFileDialog.accepted.connect(function() {
                    var chosen = bgFileDialog.file ? bgFileDialog.file.toString() : "";
                    if (chosen) {
                        StreamingPreferences.backgroundSource = StreamingPreferences.normalizeBackgroundSource(chosen);
                        StreamingPreferences.backgroundType = StreamingPreferences.BG_CUSTOM_IMAGE;
                    }
                });
            }
        }
        bgFileDialog.open();
    }

    function selectCategory(idx) {
        activeCategory = idx
        contentFlickable.contentY = 0
    }

    function isChildOfFlickable(item) {
        while (item) {
            if (item.parent === contentFlickable.contentItem) {
                return true
            }
            item = item.parent
        }
        return false
    }

    NumberAnimation {
        id: autoScrollAnimation
        target: contentFlickable
        property: "contentY"
        duration: 120
        easing.type: Easing.OutCubic
    }

    Window.onActiveFocusItemChanged: {
        var item = Window.activeFocusItem
        if (item && isChildOfFlickable(item)) {
            var pos = item.mapToItem(contentFlickable.contentItem, 0, 0)
            var scrollMargin = contentFlickable.height > 100 ? 60 : 0
            if (pos.y - scrollMargin < contentFlickable.contentY) {
                autoScrollAnimation.from = contentFlickable.contentY
                autoScrollAnimation.to = Math.max(pos.y - scrollMargin, 0)
                autoScrollAnimation.start()
            } else if (pos.y + item.height + scrollMargin > contentFlickable.contentY + contentFlickable.height) {
                autoScrollAnimation.from = contentFlickable.contentY
                autoScrollAnimation.to = Math.min(pos.y + item.height + scrollMargin - contentFlickable.height,
                                                  Math.max(0, contentFlickable.contentHeight - contentFlickable.height))
                autoScrollAnimation.start()
            }
        }
    }

    StackView.onActivated: {
        SdlGamepadKeyNavigation.setUiNavMode(true)
        if (SdlGamepadKeyNavigation.getConnectedGamepads() > 0) {
            resolutionComboBox.forceActiveFocus(Qt.TabFocus)
        }
    }

    StackView.onDeactivating: {
        SdlGamepadKeyNavigation.setUiNavMode(false)
        StreamingPreferences.save()
    }

    Component.onDestruction: {
        StreamingPreferences.save()
    }

    // Translucent dark backdrop so cards remain crisp over animated/custom backgrounds
    Rectangle {
        anchors.fill: parent
        color: "#A8090D12"
    }

    // ============================================================
    // OUTER SHELL (explicit anchors = mathematically overflow-proof)
    // ============================================================
    Item {
        id: shell
        anchors.fill: parent
        anchors.margins: 16
        clip: true

        // --------------------------------------------------------
        // LEFT SIDEBAR
        // --------------------------------------------------------
        Rectangle {
            id: sidebarCard
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: shell.width < 880 ? 200 : 232
            radius: 16
            color: "#CC0E1319"
            border.width: 1
            border.color: "#22FFFFFF"
            clip: true

            Label {
                id: categoriesHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 12
                anchors.leftMargin: 16
                anchors.rightMargin: 12
                text: qsTr("CATEGORIES")
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.2
                color: "#6B7280"
                elide: Text.ElideRight
            }

            // Scrollable navigation list (never pushes footer off-screen)
            Flickable {
                id: navFlickable
                anchors.top: categoriesHeader.bottom
                anchors.topMargin: 8
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.bottom: profileCard.top
                anchors.bottomMargin: 10
                clip: true
                contentWidth: width
                contentHeight: navCol.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: navCol
                    width: navFlickable.width
                    spacing: 4

                    Repeater {
                        model: settingsPage.categories

                        delegate: AbstractButton {
                            id: navBtn
                            width: navCol.width
                            height: 44
                            hoverEnabled: true

                            readonly property bool isCurrent: settingsPage.activeCategory === modelData.id

                            onClicked: settingsPage.selectCategory(modelData.id)

                            background: Rectangle {
                                radius: 10
                                color: navBtn.isCurrent
                                       ? "#262ECC40"
                                       : (navBtn.hovered || navBtn.activeFocus ? "#18FFFFFF" : "transparent")
                                border.width: navBtn.isCurrent ? 1 : (navBtn.activeFocus ? 1 : 0)
                                border.color: navBtn.isCurrent ? "#662ECC40" : "#44FFFFFF"

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 3
                                    width: 3
                                    height: 22
                                    radius: 1.5
                                    color: "#2ECC40"
                                    visible: navBtn.isCurrent
                                }
                            }

                            contentItem: Item {
                                width: navBtn.width
                                height: navBtn.height

                                Rectangle {
                                    id: navIconBg
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28
                                    height: 28
                                    radius: 8
                                    color: navBtn.isCurrent ? "#332ECC40" : "#14FFFFFF"

                                    Image {
                                        anchors.centerIn: parent
                                        source: modelData.icon
                                        sourceSize.width: 16
                                        sourceSize.height: 16
                                        width: 16
                                        height: 16
                                        fillMode: Image.PreserveAspectFit
                                        opacity: navBtn.isCurrent ? 1.0 : 0.8
                                    }
                                }

                                Label {
                                    anchors.left: navIconBg.right
                                    anchors.leftMargin: 10
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.title
                                    font.pixelSize: 13
                                    font.weight: navBtn.isCurrent ? Font.Bold : Font.Medium
                                    color: navBtn.isCurrent ? "#FFFFFF" : "#D1D5DB"
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }
                        }
                    }
                }
            }

            // Pinned Active Profile card (always visible at bottom of sidebar)
            Rectangle {
                id: profileCard
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 10
                height: profileCol.height + 20
                radius: 12
                color: "#162ECC40"
                border.width: 1
                border.color: "#3D2ECC40"
                clip: true

                Column {
                    id: profileCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 10
                    spacing: 4

                    Label {
                        width: parent.width
                        text: qsTr("ACTIVE PROFILE")
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 1.1
                        color: "#86EFAC"
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        text: StreamingPreferences.width + "×" + StreamingPreferences.height + " • " + StreamingPreferences.fps + " FPS"
                        font.pixelSize: 13
                        font.bold: true
                        color: "#FFFFFF"
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        text: (StreamingPreferences.bitrateKbps / 1000.0).toFixed(1) + " Mbps • " +
                              (StreamingPreferences.audioConfig === StreamingPreferences.AC_71_SURROUND ? "7.1" :
                               StreamingPreferences.audioConfig === StreamingPreferences.AC_51_SURROUND ? "5.1" : "Stereo")
                        font.pixelSize: 11
                        color: "#D1D5DB"
                        elide: Text.ElideRight
                    }

                    Flow {
                        width: parent.width
                        spacing: 5
                        visible: hdrChip.visible || vsyncChip.visible || yuvChip.visible

                        Rectangle {
                            id: hdrChip
                            visible: StreamingPreferences.enableHdr && SystemProperties.supportsHdr
                            radius: 5
                            color: "#33F59E0B"
                            border.width: 1
                            border.color: "#66F59E0B"
                            width: hdrChipLbl.implicitWidth + 10
                            height: 18
                            Label {
                                id: hdrChipLbl
                                anchors.centerIn: parent
                                text: "HDR"
                                font.pixelSize: 9
                                font.bold: true
                                color: "#FCD34D"
                            }
                        }

                        Rectangle {
                            id: vsyncChip
                            visible: StreamingPreferences.enableVsync
                            radius: 5
                            color: "#332ECC40"
                            border.width: 1
                            border.color: "#662ECC40"
                            width: vsyncChipLbl.implicitWidth + 10
                            height: 18
                            Label {
                                id: vsyncChipLbl
                                anchors.centerIn: parent
                                text: StreamingPreferences.framePacing ? "V-Sync+" : "V-Sync"
                                font.pixelSize: 9
                                font.bold: true
                                color: "#86EFAC"
                            }
                        }

                        Rectangle {
                            id: yuvChip
                            visible: StreamingPreferences.enableYUV444
                            radius: 5
                            color: "#3338BDF8"
                            border.width: 1
                            border.color: "#6638BDF8"
                            width: yuvChipLbl.implicitWidth + 10
                            height: 18
                            Label {
                                id: yuvChipLbl
                                anchors.centerIn: parent
                                text: "4:4:4"
                                font.pixelSize: 9
                                font.bold: true
                                color: "#7DD3FC"
                            }
                        }
                    }
                }
            }
        }

        // --------------------------------------------------------
        // RIGHT CONTENT AREA
        // --------------------------------------------------------
        Item {
            id: contentArea
            anchors.left: sidebarCard.right
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            clip: true

            Flickable {
                id: contentFlickable
                anchors.fill: parent
                contentWidth: width
                contentHeight: contentColumn.height + 24
                clip: true
                boundsBehavior: Flickable.OvershootBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

                Column {
                    id: contentColumn
                    readonly property int innerAvail: Math.max(240, contentFlickable.width - 14)
                    width: Math.min(innerAvail, 860)
                    x: Math.max(0, Math.round((innerAvail - width) / 2))
                    spacing: 14

                    // Category Hero Header
                    Item {
                        width: contentColumn.width
                        height: 52

                        Rectangle {
                            id: heroIconBg
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 44
                            height: 44
                            radius: 12
                            color: "#262ECC40"
                            border.width: 1
                            border.color: "#552ECC40"

                            Image {
                                anchors.centerIn: parent
                                source: settingsPage.categories[settingsPage.activeCategory].icon
                                sourceSize.width: 22
                                sourceSize.height: 22
                                width: 22
                                height: 22
                                fillMode: Image.PreserveAspectFit
                            }
                        }

                        Column {
                            anchors.left: heroIconBg.right
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Label {
                                width: parent.width
                                text: settingsPage.categories[settingsPage.activeCategory].title
                                font.pixelSize: 20
                                font.bold: true
                                color: "#FFFFFF"
                                elide: Text.ElideRight
                            }

                            Label {
                                width: parent.width
                                text: settingsPage.categories[settingsPage.activeCategory].subtitle
                                font.pixelSize: 12
                                color: "#9CA3AF"
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // ============================================================
                    // TAB 0: VIDEO & DISPLAY
                    // ============================================================
                    Column {
                        width: contentColumn.width
                        spacing: 14
                        visible: settingsPage.activeCategory === 0

                        // Card 1: Resolution, FPS & Bitrate
                        Rectangle {
                            width: parent.width
                            height: videoBasicCol.height + 36
                            radius: 14
                            color: "#C411161D"
                            border.width: 1
                            border.color: "#22FFFFFF"
                            clip: true

                            Column {
                                id: videoBasicCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 20
                                anchors.rightMargin: 20
                                anchors.topMargin: 18
                                spacing: 16

                                // Row: Resolution & FPS
                                Item {
                                    width: parent.width
                                    height: Math.max(resTextCol.height, resCtrlCol.height)

                                    Column {
                                        id: resTextCol
                                        anchors.left: parent.left
                                        anchors.right: resCtrlCol.left
                                        anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2

                                        Label {
                                            width: parent.width
                                            text: qsTr("Resolution and FPS")
                                            font.pixelSize: 14
                                            font.weight: Font.DemiBold
                                            color: "#F9FAFB"
                                            wrapMode: Text.WordWrap
                                        }
                                        Label {
                                            width: parent.width
                                            text: qsTr("Setting values too high for your PC or network connection may cause lag, stuttering, or errors.")
                                            font.pixelSize: 11
                                            color: "#9CA3AF"
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    Row {
                                        id: resCtrlCol
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        AutoResizingComboBox {
                                            id: resolutionComboBox
                                            property int lastIndexValue
                                            maximumWidth: 205
                                            textRole: "text"
                                            height: 36
                                            font.pixelSize: 13

                                            background: Rectangle {
                                                radius: 9
                                                color: resolutionComboBox.hovered ? "#222A35" : "#181E27"
                                                border.width: resolutionComboBox.activeFocus ? 2 : 1
                                                border.color: resolutionComboBox.activeFocus ? "#2ECC40" : (resolutionComboBox.hovered ? "#55FFFFFF" : "#2EFFFFFF")
                                            }

                                            function addDetectedResolution(friendlyNamePrefix, rect) {
                                                var indexToAdd = 0
                                                for (var j = 0; j < resolutionComboBox.count; j++) {
                                                    var existing_width = parseInt(resolutionListModel.get(j).video_width);
                                                    var existing_height = parseInt(resolutionListModel.get(j).video_height);
                                                    if (rect.width === existing_width && rect.height === existing_height) {
                                                        indexToAdd = -1
                                                        break
                                                    } else if (rect.width * rect.height > existing_width * existing_height) {
                                                        indexToAdd = j + 1
                                                    }
                                                }
                                                if (indexToAdd >= 0) {
                                                    resolutionListModel.insert(indexToAdd, {
                                                        "text": friendlyNamePrefix + " (" + rect.width + "x" + rect.height + ")",
                                                        "video_width": "" + rect.width,
                                                        "video_height": "" + rect.height,
                                                        "is_custom": false
                                                    })
                                                }
                                            }

                                            Component.onCompleted: {
                                                SystemProperties.refreshDisplays()
                                                var done = false
                                                for (var displayIndex = 0; !done; displayIndex++) {
                                                    var screenRect = SystemProperties.getNativeResolution(displayIndex);
                                                    var safeAreaRect = SystemProperties.getSafeAreaResolution(displayIndex);
                                                    if (screenRect.width === 0) { done = true; break }
                                                    addDetectedResolution(qsTr("Native"), screenRect)
                                                    addDetectedResolution(qsTr("Native (Excluding Notch)"), safeAreaRect)
                                                }
                                                var max_pixels = SystemProperties.maximumResolution.width * SystemProperties.maximumResolution.height;
                                                if (max_pixels > 0) {
                                                    for (var j = 0; j < resolutionComboBox.count; j++) {
                                                        var existing_width = parseInt(resolutionListModel.get(j).video_width);
                                                        var existing_height = parseInt(resolutionListModel.get(j).video_height);
                                                        if (existing_width * existing_height > max_pixels) {
                                                            resolutionListModel.remove(j)
                                                            j--
                                                        }
                                                    }
                                                }
                                                var saved_width = StreamingPreferences.width
                                                var saved_height = StreamingPreferences.height
                                                var index_set = false
                                                for (var i = 0; i < resolutionListModel.count; i++) {
                                                    var el_width = parseInt(resolutionListModel.get(i).video_width);
                                                    var el_height = parseInt(resolutionListModel.get(i).video_height);
                                                    if (saved_width === el_width && saved_height === el_height) {
                                                        currentIndex = i; index_set = true; break
                                                    }
                                                }
                                                if (!index_set) {
                                                    resolutionListModel.append({
                                                        "text": qsTr("Custom") + " (" + StreamingPreferences.width + "x" + StreamingPreferences.height + ")",
                                                        "video_width": "" + StreamingPreferences.width,
                                                        "video_height": "" + StreamingPreferences.height,
                                                        "is_custom": true
                                                    })
                                                    currentIndex = resolutionListModel.count - 1
                                                } else {
                                                    resolutionListModel.append({
                                                        "text": qsTr("Custom"),
                                                        "video_width": "",
                                                        "video_height": "",
                                                        "is_custom": true
                                                    })
                                                }
                                                recalculateWidth()
                                                lastIndexValue = currentIndex
                                            }

                                            model: ListModel {
                                                id: resolutionListModel
                                                ListElement { text: qsTr("720p");  video_width: "1280"; video_height: "720";  is_custom: false }
                                                ListElement { text: qsTr("1080p"); video_width: "1920"; video_height: "1080"; is_custom: false }
                                                ListElement { text: qsTr("1440p"); video_width: "2560"; video_height: "1440"; is_custom: false }
                                                ListElement { text: qsTr("4K");    video_width: "3840"; video_height: "2160"; is_custom: false }
                                            }

                                            function updateBitrateForSelection() {
                                                var selectedWidth = parseInt(resolutionListModel.get(currentIndex).video_width)
                                                var selectedHeight = parseInt(resolutionListModel.get(currentIndex).video_height)
                                                if (StreamingPreferences.width !== selectedWidth || StreamingPreferences.height !== selectedHeight) {
                                                    StreamingPreferences.width = selectedWidth
                                                    StreamingPreferences.height = selectedHeight
                                                    if (StreamingPreferences.autoAdjustBitrate) {
                                                        StreamingPreferences.bitrateKbps = StreamingPreferences.getDefaultBitrate(StreamingPreferences.width,
                                                                                                                                  StreamingPreferences.height,
                                                                                                                                  StreamingPreferences.fps,
                                                                                                                                  StreamingPreferences.enableYUV444);
                                                        slider.value = StreamingPreferences.bitrateKbps
                                                    }
                                                }
                                                lastIndexValue = currentIndex
                                            }

                                            onActivated: {
                                                if (resolutionListModel.get(currentIndex).is_custom) {
                                                    customResolutionDialog.open()
                                                } else {
                                                    updateBitrateForSelection()
                                                }
                                            }

                                            NavigableDialog {
                                                id: customResolutionDialog
                                                standardButtons: Dialog.Ok | Dialog.Cancel
                                                onOpened: {
                                                    widthField.forceActiveFocus()
                                                    if (customResolutionDialog.standardButton) {
                                                        customResolutionDialog.standardButton(Dialog.Ok).enabled = customResolutionDialog.isInputValid()
                                                    }
                                                }
                                                onClosed: { widthField.clear(); heightField.clear() }
                                                onRejected: { resolutionComboBox.currentIndex = resolutionComboBox.lastIndexValue }
                                                function isInputValid() {
                                                    if ((!widthField.acceptableInput && widthField.text) ||
                                                            (!heightField.acceptableInput && heightField.text)) return false
                                                    if ((!widthField.text && !widthField.placeholderText) ||
                                                            (!heightField.text && !heightField.placeholderText)) return false
                                                    return true
                                                }
                                                onAccepted: {
                                                    if (!isInputValid()) { reject(); return }
                                                    var w = widthField.text ? widthField.text : widthField.placeholderText
                                                    var h = heightField.text ? heightField.text : heightField.placeholderText
                                                    for (var i = 0; i < resolutionListModel.count; i++) {
                                                        if (resolutionListModel.get(i).is_custom) {
                                                            resolutionListModel.setProperty(i, "video_width", w)
                                                            resolutionListModel.setProperty(i, "video_height", h)
                                                            resolutionListModel.setProperty(i, "text", "Custom (" + w + "x" + h + ")")
                                                            resolutionComboBox.currentIndex = i
                                                            resolutionComboBox.updateBitrateForSelection()
                                                            resolutionComboBox.recalculateWidth()
                                                            break
                                                        }
                                                    }
                                                }
                                                ColumnLayout {
                                                    Label {
                                                        text: qsTr("Custom resolutions are not officially supported by GeForce Experience, so it will not set your host display resolution. You will need to set it manually while in game.") + "\n\n" +
                                                              qsTr("Resolutions that are not supported by your client or host PC may cause streaming errors.") + "\n"
                                                        wrapMode: Label.WordWrap
                                                        Layout.maximumWidth: 300
                                                    }
                                                    Label { text: qsTr("Enter a custom resolution:"); font.bold: true }
                                                    RowLayout {
                                                        TextField {
                                                            id: widthField; maximumLength: 5; inputMethodHints: Qt.ImhDigitsOnly
                                                            placeholderText: resolutionListModel.get(resolutionComboBox.currentIndex).video_width
                                                            validator: IntValidator { bottom: 256; top: 8192 }
                                                            focus: true
                                                            onTextChanged: { if (customResolutionDialog.standardButton) customResolutionDialog.standardButton(Dialog.Ok).enabled = customResolutionDialog.isInputValid() }
                                                            Keys.onReturnPressed: customResolutionDialog.accept()
                                                            Keys.onEnterPressed: customResolutionDialog.accept()
                                                        }
                                                        Label { text: "x"; font.bold: true }
                                                        TextField {
                                                            id: heightField; maximumLength: 5; inputMethodHints: Qt.ImhDigitsOnly
                                                            placeholderText: resolutionListModel.get(resolutionComboBox.currentIndex).video_height
                                                            validator: IntValidator { bottom: 256; top: 8192 }
                                                            onTextChanged: { if (customResolutionDialog.standardButton) customResolutionDialog.standardButton(Dialog.Ok).enabled = customResolutionDialog.isInputValid() }
                                                            Keys.onReturnPressed: customResolutionDialog.accept()
                                                            Keys.onEnterPressed: customResolutionDialog.accept()
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        AutoResizingComboBox {
                                            id: fpsComboBox
                                            property int lastIndexValue
                                            maximumWidth: 120
                                            textRole: "text"
                                            height: 36
                                            font.pixelSize: 13

                                            background: Rectangle {
                                                radius: 9
                                                color: fpsComboBox.hovered ? "#222A35" : "#181E27"
                                                border.width: fpsComboBox.activeFocus ? 2 : 1
                                                border.color: fpsComboBox.activeFocus ? "#2ECC40" : (fpsComboBox.hovered ? "#55FFFFFF" : "#2EFFFFFF")
                                            }

                                            function updateBitrateForSelection() {
                                                var selectedFps = parseInt(model.get(fpsComboBox.currentIndex).video_fps)
                                                if (StreamingPreferences.fps !== selectedFps) {
                                                    StreamingPreferences.fps = selectedFps
                                                    if (StreamingPreferences.autoAdjustBitrate) {
                                                        StreamingPreferences.bitrateKbps = StreamingPreferences.getDefaultBitrate(StreamingPreferences.width,
                                                                                                                                  StreamingPreferences.height,
                                                                                                                                  StreamingPreferences.fps,
                                                                                                                                  StreamingPreferences.enableYUV444);
                                                        slider.value = StreamingPreferences.bitrateKbps
                                                    }
                                                }
                                                lastIndexValue = currentIndex
                                            }

                                            NavigableDialog {
                                                id: customFpsDialog
                                                standardButtons: Dialog.Ok | Dialog.Cancel
                                                function isInputValid() {
                                                    if (!fpsField.acceptableInput && fpsField.text) return false
                                                    if (!fpsField.text && !fpsField.placeholderText) return false
                                                    return true
                                                }
                                                onOpened: {
                                                    fpsField.forceActiveFocus()
                                                    if (customFpsDialog.standardButton) customFpsDialog.standardButton(Dialog.Ok).enabled = customFpsDialog.isInputValid()
                                                }
                                                onClosed: fpsField.clear()
                                                onRejected: fpsComboBox.currentIndex = fpsComboBox.lastIndexValue
                                                onAccepted: {
                                                    if (!isInputValid()) { reject(); return }
                                                    var fps = fpsField.text ? fpsField.text : fpsField.placeholderText
                                                    for (var i = 0; i < fpsListModel.count; i++) {
                                                        if (fpsListModel.get(i).is_custom) {
                                                            fpsListModel.setProperty(i, "video_fps", fps)
                                                            fpsListModel.setProperty(i, "text", qsTr("Custom (%1 FPS)").arg(fps))
                                                            fpsComboBox.currentIndex = i
                                                            fpsComboBox.updateBitrateForSelection()
                                                            fpsComboBox.recalculateWidth()
                                                            break
                                                        }
                                                    }
                                                }
                                                ColumnLayout {
                                                    Label { text: qsTr("Enter a custom frame rate:"); font.bold: true }
                                                    TextField {
                                                        id: fpsField; maximumLength: 4; inputMethodHints: Qt.ImhDigitsOnly
                                                        placeholderText: fpsListModel.get(fpsComboBox.currentIndex).video_fps
                                                        validator: IntValidator { bottom: 10; top: 9999 }
                                                        focus: true
                                                        onTextChanged: { if (customFpsDialog.standardButton) customFpsDialog.standardButton(Dialog.Ok).enabled = customFpsDialog.isInputValid() }
                                                        Keys.onReturnPressed: customFpsDialog.accept()
                                                        Keys.onEnterPressed: customFpsDialog.accept()
                                                    }
                                                }
                                            }

                                            function addRefreshRateOrdered(fpsListModel, refreshRate, description, custom) {
                                                var indexToAdd = 0
                                                for (var j = 0; j < fpsListModel.count; j++) {
                                                    var existing_fps = parseInt(fpsListModel.get(j).video_fps);
                                                    if (refreshRate === existing_fps || (custom && fpsListModel.get(j).is_custom)) { indexToAdd = -1; break }
                                                    else if (refreshRate > existing_fps) { indexToAdd = j + 1 }
                                                }
                                                if (indexToAdd >= 0) {
                                                    if (custom) indexToAdd = fpsListModel.count
                                                    fpsListModel.insert(indexToAdd, { "text": description, "video_fps": "" + refreshRate, "is_custom": custom })
                                                }
                                                return indexToAdd
                                            }

                                            function reinitialize() {
                                                var done = false
                                                for (var displayIndex = 0; !done; displayIndex++) {
                                                    var refreshRate = SystemProperties.getRefreshRate(displayIndex);
                                                    if (refreshRate === 0) { done = true; break }
                                                    addRefreshRateOrdered(fpsListModel, refreshRate, qsTr("%1 FPS").arg(refreshRate), false)
                                                }
                                                var saved_fps = StreamingPreferences.fps
                                                var found = false
                                                for (var i = 0; i < model.count; i++) {
                                                    if (saved_fps === parseInt(model.get(i).video_fps)) { currentIndex = i; found = true; break }
                                                }
                                                if (!found) { currentIndex = addRefreshRateOrdered(model, saved_fps, qsTr("Custom (%1 FPS)").arg(saved_fps), true) }
                                                else { addRefreshRateOrdered(model, "", qsTr("Custom"), true) }
                                                recalculateWidth()
                                                lastIndexValue = currentIndex
                                            }

                                            Component.onCompleted: {
                                                reinitialize()
                                                languageChanged.connect(reinitialize)
                                            }

                                            model: ListModel {
                                                id: fpsListModel
                                                ListElement { text: qsTr("30 FPS"); video_fps: "30"; is_custom: false }
                                                ListElement { text: qsTr("60 FPS"); video_fps: "60"; is_custom: false }
                                            }

                                            onActivated: {
                                                if (model.get(currentIndex).is_custom) { customFpsDialog.open() }
                                                else { updateBitrateForSelection() }
                                            }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                // Row: Video Bitrate Slider
                                Column {
                                    width: parent.width
                                    spacing: 10

                                    Item {
                                        width: parent.width
                                        height: Math.max(brTextCol.height, brBadge.height)

                                        Column {
                                            id: brTextCol
                                            anchors.left: parent.left
                                            anchors.right: brBadge.left
                                            anchors.rightMargin: 12
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2

                                            Label {
                                                id: bitrateTitle
                                                width: parent.width
                                                text: qsTr("Video bitrate: %1 Mbps").arg(slider.value / 1000.0)
                                                font.pixelSize: 14
                                                font.weight: Font.DemiBold
                                                color: "#F9FAFB"
                                                wrapMode: Text.WordWrap
                                            }
                                            Label {
                                                id: bitrateDesc
                                                width: parent.width
                                                text: qsTr("Lower the bitrate on slower connections. Raise the bitrate to increase image quality.")
                                                font.pixelSize: 11
                                                color: "#9CA3AF"
                                                wrapMode: Text.WordWrap
                                            }
                                        }

                                        Rectangle {
                                            id: brBadge
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: bitrateBadgeLbl.implicitWidth + 20
                                            height: 28
                                            radius: 8
                                            color: "#262ECC40"
                                            border.width: 1
                                            border.color: "#552ECC40"

                                            Label {
                                                id: bitrateBadgeLbl
                                                anchors.centerIn: parent
                                                text: (slider.value / 1000.0).toFixed(1) + " Mbps"
                                                font.pixelSize: 12
                                                font.bold: true
                                                color: "#86EFAC"
                                            }
                                        }
                                    }

                                    Item {
                                        width: parent.width
                                        height: 36

                                        Slider {
                                            id: slider
                                            anchors.left: parent.left
                                            anchors.right: resetBitrateButton.visible ? resetBitrateButton.left : parent.right
                                            anchors.rightMargin: resetBitrateButton.visible ? 12 : 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            value: StreamingPreferences.bitrateKbps
                                            stepSize: 500
                                            from: 500
                                            to: StreamingPreferences.unlockBitrate ? 500000 : 150000
                                            snapMode: Slider.SnapOnRelease

                                            onValueChanged: {
                                                bitrateTitle.text = qsTr("Video bitrate: %1 Mbps").arg(value / 1000.0)
                                                StreamingPreferences.bitrateKbps = value
                                            }
                                            onMoved: StreamingPreferences.autoAdjustBitrate = false
                                            Component.onCompleted: languageChanged.connect(valueChanged)
                                        }

                                        AbstractButton {
                                            id: resetBitrateButton
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: StreamingPreferences.bitrateKbps !== StreamingPreferences.getDefaultBitrate(StreamingPreferences.width, StreamingPreferences.height, StreamingPreferences.fps, StreamingPreferences.enableYUV444)
                                            width: resetBitrateLbl.implicitWidth + 20
                                            height: 30
                                            hoverEnabled: true
                                            onClicked: {
                                                var defaultBitrate = StreamingPreferences.getDefaultBitrate(StreamingPreferences.width, StreamingPreferences.height, StreamingPreferences.fps, StreamingPreferences.enableYUV444)
                                                StreamingPreferences.bitrateKbps = defaultBitrate
                                                StreamingPreferences.autoAdjustBitrate = true
                                                slider.value = defaultBitrate
                                            }
                                            background: Rectangle {
                                                radius: 8
                                                color: resetBitrateButton.hovered ? "#2EFFFFFF" : "#1AFFFFFF"
                                                border.width: 1
                                                border.color: "#33FFFFFF"
                                            }
                                            contentItem: Label {
                                                id: resetBitrateLbl
                                                text: qsTr("Use Default (%1 Mbps)").arg(StreamingPreferences.getDefaultBitrate(StreamingPreferences.width, StreamingPreferences.height, StreamingPreferences.fps, StreamingPreferences.enableYUV444) / 1000.0)
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                                color: "#E5E7EB"
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Card 2: Display Mode, V-Sync, Frame Pacing & HDR
                        Rectangle {
                            width: parent.width
                            height: videoDisplayCol.height + 36
                            radius: 14
                            color: "#C411161D"
                            border.width: 1
                            border.color: "#22FFFFFF"
                            clip: true

                            Column {
                                id: videoDisplayCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 20
                                anchors.rightMargin: 20
                                anchors.topMargin: 18
                                spacing: 14

                                // Display Mode
                                Item {
                                    width: parent.width
                                    height: Math.max(dmTextCol.height, windowModeComboBox.height)
                                    visible: SystemProperties.hasDesktopEnvironment

                                    Column {
                                        id: dmTextCol
                                        anchors.left: parent.left
                                        anchors.right: windowModeComboBox.left
                                        anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2

                                        Label { width: parent.width; text: qsTr("Display mode"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label {
                                            width: parent.width
                                            text: qsTr("Fullscreen generally provides the best performance, but borderless windowed may work better with features like macOS Spaces, Alt+Tab, screenshot tools, on-screen overlays, etc.")
                                            font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap
                                        }
                                    }

                                    AutoResizingComboBox {
                                        id: windowModeComboBox
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: SystemProperties.hasDesktopEnvironment
                                        enabled: !SystemProperties.rendererAlwaysFullScreen
                                        maximumWidth: 220
                                        hoverEnabled: true
                                        textRole: "text"
                                        height: 36
                                        font.pixelSize: 13
                                        background: Rectangle {
                                            radius: 9
                                            color: windowModeComboBox.hovered ? "#222A35" : "#181E27"
                                            border.width: windowModeComboBox.activeFocus ? 2 : 1
                                            border.color: windowModeComboBox.activeFocus ? "#2ECC40" : (windowModeComboBox.hovered ? "#55FFFFFF" : "#2EFFFFFF")
                                        }
                                        function createModel() {
                                            var m = Qt.createQmlObject('import QtQuick 2.0; ListModel {}', parent, '')
                                            m.append({ text: qsTr("Fullscreen"), val: StreamingPreferences.WM_FULLSCREEN })
                                            m.append({ text: qsTr("Borderless windowed"), val: StreamingPreferences.WM_FULLSCREEN_DESKTOP })
                                            m.append({ text: qsTr("Windowed"), val: StreamingPreferences.WM_WINDOWED })
                                            for (var i = 0; i < m.count; i++) {
                                                if (m.get(i).val === StreamingPreferences.recommendedFullScreenMode) {
                                                    m.get(i).text += " " + qsTr("(Recommended)")
                                                    m.move(i, 0, 1)
                                                    break
                                                }
                                            }
                                            return m
                                        }
                                        function reinitialize() {
                                            if (!visible) return
                                            model = createModel()
                                            currentIndex = 0
                                            var savedWm = StreamingPreferences.windowMode
                                            for (var i = 0; i < model.count; i++) {
                                                if (savedWm === model.get(i).val) { currentIndex = i; break }
                                            }
                                            activated(currentIndex)
                                        }
                                        Component.onCompleted: { reinitialize(); languageChanged.connect(reinitialize) }
                                        onActivated: StreamingPreferences.windowMode = model.get(currentIndex).val
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF"; visible: SystemProperties.hasDesktopEnvironment }

                                // V-Sync
                                Item {
                                    width: parent.width
                                    height: Math.max(vsyncTextCol.height, 28)
                                    Column {
                                        id: vsyncTextCol
                                        anchors.left: parent.left; anchors.right: vsyncCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("V-Sync"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Disabling V-Sync allows sub-frame rendering latency, but it can display visible tearing"); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: vsyncCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0; hoverEnabled: true
                                        checked: StreamingPreferences.enableVsync
                                        onCheckedChanged: StreamingPreferences.enableVsync = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: vsyncCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: vsyncCheck.activeFocus ? 2 : 1
                                            border.color: vsyncCheck.activeFocus ? "#FFFFFF" : (vsyncCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle {
                                                width: 20; height: 20; radius: 10; y: 3
                                                x: vsyncCheck.checked ? 25 : 3; color: "#FFFFFF"
                                                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                            }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                // Frame pacing
                                Item {
                                    width: parent.width
                                    height: Math.max(fpTextCol.height, 28)
                                    opacity: framePacingCheck.enabled ? 1.0 : 0.45
                                    Column {
                                        id: fpTextCol
                                        anchors.left: parent.left; anchors.right: framePacingCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Frame pacing"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Frame pacing reduces micro-stutter by delaying frames that come in too early"); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: framePacingCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0; hoverEnabled: true
                                        enabled: StreamingPreferences.enableVsync
                                        checked: StreamingPreferences.enableVsync && StreamingPreferences.framePacing
                                        onCheckedChanged: StreamingPreferences.framePacing = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: framePacingCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: framePacingCheck.activeFocus ? 2 : 1
                                            border.color: framePacingCheck.activeFocus ? "#FFFFFF" : (framePacingCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle {
                                                width: 20; height: 20; radius: 10; y: 3
                                                x: framePacingCheck.checked ? 25 : 3; color: "#FFFFFF"
                                                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                            }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                // HDR
                                Item {
                                    width: parent.width
                                    height: Math.max(hdrTextCol.height, 28)
                                    opacity: enableHdr.enabled ? 1.0 : 0.45
                                    Column {
                                        id: hdrTextCol
                                        anchors.left: parent.left; anchors.right: enableHdr.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Enable HDR"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label {
                                            width: parent.width
                                            text: enableHdr.enabled
                                                  ? qsTr("The stream will be HDR-capable, but some games may require an HDR monitor on your host PC to enable HDR mode.")
                                                  : qsTr("HDR streaming is not supported on this PC.")
                                            font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap
                                        }
                                    }
                                    CheckBox {
                                        id: enableHdr
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        enabled: SystemProperties.supportsHdr
                                        checked: enabled && StreamingPreferences.enableHdr
                                        onCheckedChanged: StreamingPreferences.enableHdr = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: enableHdr.checked ? "#2ECC40" : "#30363D"
                                            border.width: enableHdr.activeFocus ? 2 : 1
                                            border.color: enableHdr.activeFocus ? "#FFFFFF" : (enableHdr.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle {
                                                width: 20; height: 20; radius: 10; y: 3
                                                x: enableHdr.checked ? 25 : 3; color: "#FFFFFF"
                                                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ============================================================
                    // TAB 1: AUDIO
                    // ============================================================
                    Rectangle {
                        width: contentColumn.width
                        height: audioCol.height + 36
                        radius: 14
                        color: "#C411161D"
                        border.width: 1
                        border.color: "#22FFFFFF"
                        clip: true
                        visible: settingsPage.activeCategory === 1

                        Column {
                            id: audioCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                            spacing: 14

                            Item {
                                width: parent.width
                                height: Math.max(acTextCol.height, audioComboBox.height)
                                Column {
                                    id: acTextCol
                                    anchors.left: parent.left; anchors.right: audioComboBox.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Label { width: parent.width; text: qsTr("Audio configuration"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label { width: parent.width; text: qsTr("Choose the speaker channel layout sent from your host PC."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                }
                                AutoResizingComboBox {
                                    id: audioComboBox
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    maximumWidth: 210; textRole: "text"; height: 36; font.pixelSize: 13
                                    background: Rectangle {
                                        radius: 9; color: audioComboBox.hovered ? "#222A35" : "#181E27"
                                        border.width: audioComboBox.activeFocus ? 2 : 1
                                        border.color: audioComboBox.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                    }
                                    Component.onCompleted: {
                                        var saved_audio = StreamingPreferences.audioConfig; currentIndex = 0
                                        for (var i = 0; i < audioListModel.count; i++) {
                                            if (saved_audio === audioListModel.get(i).val) { currentIndex = i; break }
                                        }
                                        activated(currentIndex)
                                    }
                                    model: ListModel {
                                        id: audioListModel
                                        ListElement { text: qsTr("Stereo");            val: StreamingPreferences.AC_STEREO }
                                        ListElement { text: qsTr("5.1 surround sound"); val: StreamingPreferences.AC_51_SURROUND }
                                        ListElement { text: qsTr("7.1 surround sound"); val: StreamingPreferences.AC_71_SURROUND }
                                    }
                                    onActivated: StreamingPreferences.audioConfig = audioListModel.get(currentIndex).val
                                }
                            }

                            Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                            Item {
                                width: parent.width; height: Math.max(apTextCol.height, 28)
                                Column {
                                    id: apTextCol
                                    anchors.left: parent.left; anchors.right: audioPcCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Label { width: parent.width; text: qsTr("Mute host PC speakers while streaming"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label { width: parent.width; text: qsTr("You must restart any game currently in progress for this setting to take effect"); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                }
                                CheckBox {
                                    id: audioPcCheck
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 48; height: 26; padding: 0
                                    checked: !StreamingPreferences.playAudioOnHost
                                    onCheckedChanged: StreamingPreferences.playAudioOnHost = !checked
                                    contentItem: Item {}
                                    indicator: Rectangle {
                                        width: 48; height: 26; radius: 13
                                        color: audioPcCheck.checked ? "#2ECC40" : "#30363D"
                                        border.width: audioPcCheck.activeFocus ? 2 : 1
                                        border.color: audioPcCheck.activeFocus ? "#FFFFFF" : (audioPcCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Rectangle { width: 20; height: 20; radius: 10; y: 3; x: audioPcCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                    }
                                }
                            }

                            Rectangle { width: parent.width; height: 1; color: "#18FFFFFF"; visible: SystemProperties.hasDesktopEnvironment }

                            Item {
                                width: parent.width; height: Math.max(moflTextCol.height, 28)
                                visible: SystemProperties.hasDesktopEnvironment
                                Column {
                                    id: moflTextCol
                                    anchors.left: parent.left; anchors.right: muteOnFocusLossCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Label { width: parent.width; text: qsTr("Mute audio stream when Moonlight is not the active window"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label { width: parent.width; text: qsTr("Mutes Moonlight's audio when you Alt+Tab out of the stream or click on a different window."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                }
                                CheckBox {
                                    id: muteOnFocusLossCheck
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 48; height: 26; padding: 0
                                    checked: StreamingPreferences.muteOnFocusLoss
                                    onCheckedChanged: StreamingPreferences.muteOnFocusLoss = checked
                                    contentItem: Item {}
                                    indicator: Rectangle {
                                        width: 48; height: 26; radius: 13
                                        color: muteOnFocusLossCheck.checked ? "#2ECC40" : "#30363D"
                                        border.width: muteOnFocusLossCheck.activeFocus ? 2 : 1
                                        border.color: muteOnFocusLossCheck.activeFocus ? "#FFFFFF" : (muteOnFocusLossCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Rectangle { width: 20; height: 20; radius: 10; y: 3; x: muteOnFocusLossCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                    }
                                }
                            }
                        }
                    }

                    // ============================================================
                    // TAB 2: HOST & STREAMING
                    // ============================================================
                    Rectangle {
                        width: contentColumn.width
                        height: hostCol.height + 36
                        radius: 14
                        color: "#C411161D"
                        border.width: 1
                        border.color: "#22FFFFFF"
                        clip: true
                        visible: settingsPage.activeCategory === 2

                        Column {
                            id: hostCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                            spacing: 14

                            Item {
                                width: parent.width; height: Math.max(optTextCol.height, 28)
                                Column {
                                    id: optTextCol
                                    anchors.left: parent.left; anchors.right: optimizeGameSettingsCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Label { width: parent.width; text: qsTr("Optimize game settings for streaming"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label { width: parent.width; text: qsTr("Automatically adjust compatible game resolution and graphics settings on the host."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                }
                                CheckBox {
                                    id: optimizeGameSettingsCheck
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 48; height: 26; padding: 0
                                    checked: StreamingPreferences.gameOptimizations
                                    onCheckedChanged: StreamingPreferences.gameOptimizations = checked
                                    contentItem: Item {}
                                    indicator: Rectangle {
                                        width: 48; height: 26; radius: 13
                                        color: optimizeGameSettingsCheck.checked ? "#2ECC40" : "#30363D"
                                        border.width: optimizeGameSettingsCheck.activeFocus ? 2 : 1
                                        border.color: optimizeGameSettingsCheck.activeFocus ? "#FFFFFF" : (optimizeGameSettingsCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Rectangle { width: 20; height: 20; radius: 10; y: 3; x: optimizeGameSettingsCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                    }
                                }
                            }

                            Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                            Item {
                                width: parent.width; height: Math.max(qaTextCol.height, 28)
                                Column {
                                    id: qaTextCol
                                    anchors.left: parent.left; anchors.right: quitAppAfter.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Label { width: parent.width; text: qsTr("Quit app on host PC after ending stream"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label { width: parent.width; text: qsTr("This will close the app or game you are streaming when you end your stream. You will lose any unsaved progress!"); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                }
                                CheckBox {
                                    id: quitAppAfter
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 48; height: 26; padding: 0
                                    checked: StreamingPreferences.quitAppAfter
                                    onCheckedChanged: StreamingPreferences.quitAppAfter = checked
                                    contentItem: Item {}
                                    indicator: Rectangle {
                                        width: 48; height: 26; radius: 13
                                        color: quitAppAfter.checked ? "#2ECC40" : "#30363D"
                                        border.width: quitAppAfter.activeFocus ? 2 : 1
                                        border.color: quitAppAfter.activeFocus ? "#FFFFFF" : (quitAppAfter.checked ? "#662ECC40" : "#44FFFFFF")
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Rectangle { width: 20; height: 20; radius: 10; y: 3; x: quitAppAfter.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                    }
                                }
                            }

                            Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                            Item {
                                width: parent.width; height: Math.max(poTextCol.height, 28)
                                Column {
                                    id: poTextCol
                                    anchors.left: parent.left; anchors.right: showPerformanceOverlay.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Label { width: parent.width; text: qsTr("Show performance stats while streaming"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label {
                                        width: parent.width
                                        text: qsTr("Display real-time stream performance information while streaming.") + " " +
                                              qsTr("You can toggle it at any time while streaming using Ctrl+Alt+Shift+S or Select+L1+R1+X.")
                                        font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap
                                    }
                                }
                                CheckBox {
                                    id: showPerformanceOverlay
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 48; height: 26; padding: 0
                                    checked: StreamingPreferences.showPerformanceOverlay
                                    onCheckedChanged: StreamingPreferences.showPerformanceOverlay = checked
                                    contentItem: Item {}
                                    indicator: Rectangle {
                                        width: 48; height: 26; radius: 13
                                        color: showPerformanceOverlay.checked ? "#2ECC40" : "#30363D"
                                        border.width: showPerformanceOverlay.activeFocus ? 2 : 1
                                        border.color: showPerformanceOverlay.activeFocus ? "#FFFFFF" : (showPerformanceOverlay.checked ? "#662ECC40" : "#44FFFFFF")
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Rectangle { width: 20; height: 20; radius: 10; y: 3; x: showPerformanceOverlay.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                    }
                                }
                            }
                        }
                    }

                    // ============================================================
                    // TAB 3: INPUT & GAMEPAD
                    // ============================================================
                    Column {
                        width: contentColumn.width
                        spacing: 14
                        visible: settingsPage.activeCategory === 3

                        // Mouse & Keyboard Card
                        Rectangle {
                            width: parent.width; height: inputCardCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: inputCardCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 14

                                Label { text: qsTr("Mouse & Keyboard"); font.pixelSize: 12; font.bold: true; color: "#86EFAC" }

                                Item {
                                    width: parent.width; height: Math.max(amTextCol.height, 28)
                                    Column {
                                        id: amTextCol
                                        anchors.left: parent.left; anchors.right: absoluteMouseCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Optimize mouse for remote desktop instead of games"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("This enables seamless mouse control without capturing the client's mouse cursor. It is ideal for remote desktop usage but will not work in most games.") + " " + qsTr("You can toggle this while streaming using Ctrl+Alt+Shift+M."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: absoluteMouseCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0; hoverEnabled: true
                                        checked: StreamingPreferences.absoluteMouseMode
                                        onCheckedChanged: StreamingPreferences.absoluteMouseMode = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: absoluteMouseCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: absoluteMouseCheck.activeFocus ? 2 : 1
                                            border.color: absoluteMouseCheck.activeFocus ? "#FFFFFF" : (absoluteMouseCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: absoluteMouseCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(cskTextCol.height, cskCtrlRow.height)
                                    Column {
                                        id: cskTextCol
                                        anchors.left: parent.left; anchors.right: cskCtrlRow.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Capture system keyboard shortcuts"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("This enables the capture of system-wide keyboard shortcuts like Alt+Tab that would normally be handled by the client OS while streaming."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    Row {
                                        id: cskCtrlRow
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 10
                                        AutoResizingComboBox {
                                            id: captureSysKeysModeCombo
                                            anchors.verticalCenter: parent.verticalCenter
                                            enabled: captureSysKeysCheck.checked && captureSysKeysCheck.enabled
                                            maximumWidth: 150; textRole: "text"; height: 34; font.pixelSize: 12
                                            background: Rectangle {
                                                radius: 8; color: captureSysKeysModeCombo.hovered ? "#222A35" : "#181E27"
                                                border.width: captureSysKeysModeCombo.activeFocus ? 2 : 1
                                                border.color: captureSysKeysModeCombo.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                            }
                                            Component.onCompleted: {
                                                if (!visible) return
                                                var saved = StreamingPreferences.captureSysKeysMode; currentIndex = 0
                                                for (var i = 0; i < captureSysKeysModeListModel.count; i++) {
                                                    if (saved === captureSysKeysModeListModel.get(i).val) { currentIndex = i; break }
                                                }
                                                activated(currentIndex)
                                            }
                                            model: ListModel {
                                                id: captureSysKeysModeListModel
                                                ListElement { text: qsTr("in fullscreen"); val: StreamingPreferences.CSK_FULLSCREEN }
                                                ListElement { text: qsTr("always");        val: StreamingPreferences.CSK_ALWAYS }
                                            }
                                            function updatePref() {
                                                StreamingPreferences.captureSysKeysMode = enabled ? captureSysKeysModeListModel.get(currentIndex).val : StreamingPreferences.CSK_OFF
                                            }
                                            onActivated: updatePref()
                                            onEnabledChanged: updatePref()
                                        }
                                        CheckBox {
                                            id: captureSysKeysCheck
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 48; height: 26; padding: 0; hoverEnabled: true
                                            enabled: SystemProperties.hasDesktopEnvironment
                                            checked: StreamingPreferences.captureSysKeysMode !== StreamingPreferences.CSK_OFF || !SystemProperties.hasDesktopEnvironment
                                            contentItem: Item {}
                                            indicator: Rectangle {
                                                width: 48; height: 26; radius: 13
                                                color: captureSysKeysCheck.checked ? "#2ECC40" : "#30363D"
                                                border.width: captureSysKeysCheck.activeFocus ? 2 : 1
                                                border.color: captureSysKeysCheck.activeFocus ? "#FFFFFF" : (captureSysKeysCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                                Behavior on color { ColorAnimation { duration: 140 } }
                                                Rectangle { width: 20; height: 20; radius: 10; y: 3; x: captureSysKeysCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                            }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(atTextCol.height, 28)
                                    Column {
                                        id: atTextCol
                                        anchors.left: parent.left; anchors.right: absoluteTouchCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Use touchscreen as a virtual trackpad"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("When checked, the touchscreen acts like a trackpad. When unchecked, the touchscreen will directly control the mouse pointer."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: absoluteTouchCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0; hoverEnabled: true
                                        checked: !StreamingPreferences.absoluteTouchMode
                                        onCheckedChanged: StreamingPreferences.absoluteTouchMode = !checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: absoluteTouchCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: absoluteTouchCheck.activeFocus ? 2 : 1
                                            border.color: absoluteTouchCheck.activeFocus ? "#FFFFFF" : (absoluteTouchCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: absoluteTouchCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(smLbl.height, 28)
                                    Label { id: smLbl; anchors.left: parent.left; anchors.right: swapMouseButtonsCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Swap left and right mouse buttons"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    CheckBox {
                                        id: swapMouseButtonsCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.swapMouseButtons
                                        onCheckedChanged: StreamingPreferences.swapMouseButtons = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: swapMouseButtonsCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: swapMouseButtonsCheck.activeFocus ? 2 : 1
                                            border.color: swapMouseButtonsCheck.activeFocus ? "#FFFFFF" : (swapMouseButtonsCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: swapMouseButtonsCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(rsLbl.height, 28)
                                    Label { id: rsLbl; anchors.left: parent.left; anchors.right: reverseScrollButtonsCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Reverse mouse scrolling direction"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    CheckBox {
                                        id: reverseScrollButtonsCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.reverseScrollDirection
                                        onCheckedChanged: StreamingPreferences.reverseScrollDirection = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: reverseScrollButtonsCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: reverseScrollButtonsCheck.activeFocus ? 2 : 1
                                            border.color: reverseScrollButtonsCheck.activeFocus ? "#FFFFFF" : (reverseScrollButtonsCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: reverseScrollButtonsCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }
                            }
                        }

                        // Gamepad Settings Card
                        Rectangle {
                            width: parent.width; height: gamepadCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: gamepadCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 14

                                Label { text: qsTr("Gamepad Settings"); font.pixelSize: 12; font.bold: true; color: "#86EFAC" }

                                Item {
                                    width: parent.width; height: Math.max(sfTextCol.height, 28)
                                    Column {
                                        id: sfTextCol
                                        anchors.left: parent.left; anchors.right: swapFaceButtonsCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Swap A/B and X/Y gamepad buttons"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("This switches gamepads into a Nintendo-style button layout"); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: swapFaceButtonsCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.swapFaceButtons
                                        onCheckedChanged: StreamingPreferences.swapFaceButtons = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: swapFaceButtonsCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: swapFaceButtonsCheck.activeFocus ? 2 : 1
                                            border.color: swapFaceButtonsCheck.activeFocus ? "#FFFFFF" : (swapFaceButtonsCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: swapFaceButtonsCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(scTextCol.height, 28)
                                    Column {
                                        id: scTextCol
                                        anchors.left: parent.left; anchors.right: singleControllerCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Force gamepad #1 always connected"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Forces a single gamepad to always stay connected to the host, even if no gamepads are actually connected to this PC."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: singleControllerCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: !StreamingPreferences.multiController
                                        onCheckedChanged: StreamingPreferences.multiController = !checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: singleControllerCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: singleControllerCheck.activeFocus ? 2 : 1
                                            border.color: singleControllerCheck.activeFocus ? "#FFFFFF" : (singleControllerCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: singleControllerCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(gmLbl.height, 28)
                                    Label { id: gmLbl; anchors.left: parent.left; anchors.right: gamepadMouseCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Enable mouse control with gamepads by holding the 'Start' button"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    CheckBox {
                                        id: gamepadMouseCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.gamepadMouse
                                        onCheckedChanged: StreamingPreferences.gamepadMouse = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: gamepadMouseCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: gamepadMouseCheck.activeFocus ? 2 : 1
                                            border.color: gamepadMouseCheck.activeFocus ? "#FFFFFF" : (gamepadMouseCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: gamepadMouseCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF"; visible: SystemProperties.hasDesktopEnvironment }

                                Item {
                                    width: parent.width; height: Math.max(bgPadTextCol.height, 28)
                                    visible: SystemProperties.hasDesktopEnvironment
                                    Column {
                                        id: bgPadTextCol
                                        anchors.left: parent.left; anchors.right: backgroundGamepadCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Process gamepad input when Moonlight is in the background"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Allows Moonlight to capture gamepad inputs even if it's not the current window in focus"); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: backgroundGamepadCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.backgroundGamepad
                                        onCheckedChanged: StreamingPreferences.backgroundGamepad = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: backgroundGamepadCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: backgroundGamepadCheck.activeFocus ? 2 : 1
                                            border.color: backgroundGamepadCheck.activeFocus ? "#FFFFFF" : (backgroundGamepadCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: backgroundGamepadCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ============================================================
                    // TAB 4: APPEARANCE & UI
                    // ============================================================
                    Column {
                        width: contentColumn.width
                        spacing: 14
                        visible: settingsPage.activeCategory === 4

                        // Background Theme Picker Card
                        Rectangle {
                            width: parent.width; height: bgThemeCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: bgThemeCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 14

                                Column {
                                    width: parent.width; spacing: 2
                                    Label { width: parent.width; text: qsTr("App background"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    Label { width: parent.width; text: qsTr("Choose an animated Xbox theme or a custom static/animated image (.gif, .webp, .png, .jpg)."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                }

                                Grid {
                                    id: bgThemeGrid
                                    width: parent.width
                                    columns: width < 560 ? 2 : 4
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    readonly property int cardWidth: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                                    Repeater {
                                        model: [
                                            { val: StreamingPreferences.BG_XBOX_MOTES,   title: qsTr("Dynamic Motes"), sub: qsTr("Animated"),     c1: "#0B2E19", c2: "#1F9D55" },
                                            { val: StreamingPreferences.BG_XBOX_WAVES,   title: qsTr("Dynamic Waves"), sub: qsTr("Aurora"),       c1: "#0B2530", c2: "#10B981" },
                                            { val: StreamingPreferences.BG_DEFAULT_DARK, title: qsTr("Default Dark"),  sub: qsTr("Minimal"),      c1: "#0B0F12", c2: "#1F2937" },
                                            { val: StreamingPreferences.BG_CUSTOM_IMAGE, title: qsTr("Custom / GIF"),  sub: qsTr("Image or GIF"), c1: "#1E1B2E", c2: "#4C1D95" }
                                        ]

                                        delegate: AbstractButton {
                                            id: bgCardBtn
                                            width: bgThemeGrid.cardWidth
                                            height: 90
                                            hoverEnabled: true

                                            readonly property bool isChosen: StreamingPreferences.backgroundType === modelData.val

                                            onClicked: StreamingPreferences.backgroundType = modelData.val

                                            background: Rectangle {
                                                radius: 12
                                                color: bgCardBtn.isChosen ? "#282ECC40" : (bgCardBtn.hovered ? "#1EFFFFFF" : "#12FFFFFF")
                                                border.width: bgCardBtn.isChosen ? 2 : 1
                                                border.color: bgCardBtn.isChosen ? "#2ECC40" : (bgCardBtn.hovered ? "#44FFFFFF" : "#22FFFFFF")
                                            }

                                            contentItem: Item {
                                                width: bgCardBtn.width
                                                height: bgCardBtn.height

                                                Rectangle {
                                                    id: swatch
                                                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                                    anchors.margins: 8
                                                    height: 44
                                                    radius: 8
                                                    gradient: Gradient {
                                                        GradientStop { position: 0.0; color: modelData.c1 }
                                                        GradientStop { position: 1.0; color: modelData.c2 }
                                                    }
                                                    border.width: 1
                                                    border.color: "#22FFFFFF"

                                                    Rectangle {
                                                        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                                                        width: 16; height: 16; radius: 8
                                                        color: "#2ECC40"
                                                        visible: bgCardBtn.isChosen
                                                        Label { anchors.centerIn: parent; text: "✓"; font.pixelSize: 10; font.bold: true; color: "#FFFFFF" }
                                                    }
                                                }

                                                Column {
                                                    anchors.top: swatch.bottom; anchors.topMargin: 5
                                                    anchors.left: parent.left; anchors.right: parent.right
                                                    anchors.leftMargin: 9; anchors.rightMargin: 9
                                                    spacing: 0
                                                    Label {
                                                        width: parent.width; text: modelData.title
                                                        font.pixelSize: 11; font.weight: bgCardBtn.isChosen ? Font.Bold : Font.DemiBold
                                                        color: "#FFFFFF"; elide: Text.ElideRight
                                                    }
                                                    Label {
                                                        width: parent.width; text: modelData.sub
                                                        font.pixelSize: 9; color: "#9CA3AF"; elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width; height: 38
                                    visible: StreamingPreferences.backgroundType === StreamingPreferences.BG_CUSTOM_IMAGE

                                    TextField {
                                        id: bgPathField
                                        anchors.left: parent.left
                                        anchors.right: browseBgBtn.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 36
                                        placeholderText: qsTr("Path or file:// URL (.gif, .webp, .png, .jpg)")
                                        text: StreamingPreferences.backgroundSource
                                        color: "#FFFFFF"
                                        placeholderTextColor: "#6B7280"
                                        selectByMouse: true
                                        background: Rectangle {
                                            radius: 9; color: "#181E27"
                                            border.width: bgPathField.activeFocus ? 2 : 1
                                            border.color: bgPathField.activeFocus ? "#2ECC40" : "#30FFFFFF"
                                        }
                                        onEditingFinished: {
                                            var normalized = StreamingPreferences.normalizeBackgroundSource(text)
                                            if (normalized !== StreamingPreferences.backgroundSource) {
                                                StreamingPreferences.backgroundSource = normalized
                                            }
                                        }
                                        Keys.onReturnPressed: editingFinished()
                                        Keys.onEnterPressed: editingFinished()
                                    }

                                    AbstractButton {
                                        id: browseBgBtn
                                        anchors.right: clearBgBtn.visible ? clearBgBtn.left : parent.right
                                        anchors.rightMargin: clearBgBtn.visible ? 8 : 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 92; height: 36; hoverEnabled: true
                                        onClicked: settingsPage.openBackgroundFileDialog()
                                        background: Rectangle { radius: 9; color: browseBgBtn.hovered ? "#2ECC40" : "#1D9B35"; border.width: 1; border.color: "#662ECC40" }
                                        contentItem: Label { text: qsTr("Browse..."); font.pixelSize: 12; font.bold: true; color: "#FFFFFF"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                    }

                                    AbstractButton {
                                        id: clearBgBtn
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: StreamingPreferences.backgroundSource !== ""
                                        width: 68; height: 36; hoverEnabled: true
                                        onClicked: StreamingPreferences.backgroundSource = ""
                                        background: Rectangle { radius: 9; color: clearBgBtn.hovered ? "#33EF4444" : "#1EFFFFFF"; border.width: 1; border.color: "#33FFFFFF" }
                                        contentItem: Label { text: qsTr("Clear"); font.pixelSize: 12; font.weight: Font.Medium; color: "#E5E7EB"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                    }
                                }

                                Column {
                                    width: parent.width; spacing: 4
                                    visible: StreamingPreferences.backgroundType === StreamingPreferences.BG_CUSTOM_IMAGE
                                    Label { width: parent.width; text: qsTr("Background dimming: %1%").arg(StreamingPreferences.backgroundDim); font.pixelSize: 12; font.weight: Font.Medium; color: "#E5E7EB" }
                                    Slider {
                                        id: bgDimSlider; width: parent.width
                                        from: 0; to: 90; stepSize: 5
                                        value: StreamingPreferences.backgroundDim
                                        onMoved: StreamingPreferences.backgroundDim = value
                                    }
                                }
                            }
                        }

                        // Language & Window Preferences Card
                        Rectangle {
                            width: parent.width; height: uiPrefsCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: uiPrefsCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 14

                                Item {
                                    width: parent.width; height: Math.max(langLbl.height, languageComboBox.height)
                                    Label { id: langLbl; anchors.left: parent.left; anchors.right: languageComboBox.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Language"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    AutoResizingComboBox {
                                        id: languageComboBox
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        maximumWidth: 210; textRole: "text"; height: 36; font.pixelSize: 13
                                        background: Rectangle {
                                            radius: 9; color: languageComboBox.hovered ? "#222A35" : "#181E27"
                                            border.width: languageComboBox.activeFocus ? 2 : 1
                                            border.color: languageComboBox.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                        }
                                        Component.onCompleted: {
                                            var saved_language = StreamingPreferences.language; currentIndex = 0
                                            for (var i = 0; i < languageListModel.count; i++) {
                                                if (saved_language === languageListModel.get(i).val) { currentIndex = i; break }
                                            }
                                            activated(currentIndex)
                                        }
                                        model: ListModel {
                                            id: languageListModel
                                            ListElement { text: qsTr("Automatic"); val: StreamingPreferences.LANG_AUTO }
                                            ListElement { text: "Deutsch"; val: StreamingPreferences.LANG_DE }
                                            ListElement { text: "English"; val: StreamingPreferences.LANG_EN }
                                            ListElement { text: "Français"; val: StreamingPreferences.LANG_FR }
                                            ListElement { text: "简体中文"; val: StreamingPreferences.LANG_ZH_CN }
                                            ListElement { text: "Norwegian Bokmål"; val: StreamingPreferences.LANG_NB_NO }
                                            ListElement { text: "русский"; val: StreamingPreferences.LANG_RU }
                                            ListElement { text: "Español"; val: StreamingPreferences.LANG_ES }
                                            ListElement { text: "日本語"; val: StreamingPreferences.LANG_JA }
                                            ListElement { text: "Tiếng Việt"; val: StreamingPreferences.LANG_VI }
                                            ListElement { text: "ภาษาไทย"; val: StreamingPreferences.LANG_TH }
                                            ListElement { text: "한국어"; val: StreamingPreferences.LANG_KO }
                                            ListElement { text: "Magyar"; val: StreamingPreferences.LANG_HU }
                                            ListElement { text: "Nederlands"; val: StreamingPreferences.LANG_NL }
                                            ListElement { text: "Svenska"; val: StreamingPreferences.LANG_SV }
                                            ListElement { text: "Türkçe"; val: StreamingPreferences.LANG_TR }
                                            ListElement { text: "繁體中文"; val: StreamingPreferences.LANG_ZH_TW }
                                            ListElement { text: "Português"; val: StreamingPreferences.LANG_PT }
                                            ListElement { text: "Português do Brasil"; val: StreamingPreferences.LANG_PT_BR }
                                            ListElement { text: "Ελληνικά"; val: StreamingPreferences.LANG_EL }
                                            ListElement { text: "Italiano"; val: StreamingPreferences.LANG_IT }
                                            ListElement { text: "Język polski"; val: StreamingPreferences.LANG_PL }
                                            ListElement { text: "Čeština"; val: StreamingPreferences.LANG_CS }
                                            ListElement { text: "Български"; val: StreamingPreferences.LANG_BG }
                                            ListElement { text: "தமிழ்"; val: StreamingPreferences.LANG_TA }
                                        }
                                        onActivated: {
                                            var new_language = languageListModel.get(currentIndex).val
                                            if (StreamingPreferences.language !== new_language) {
                                                StreamingPreferences.language = new_language
                                                if (!StreamingPreferences.retranslate()) {
                                                    ToolTip.show(qsTr("You must restart Moonlight for this change to take effect"), 5000)
                                                } else {
                                                    window.clearOnBack = true
                                                    languageChanged()
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF"; visible: SystemProperties.hasDesktopEnvironment }

                                Item {
                                    width: parent.width; height: Math.max(uiDmLbl.height, uiDisplayModeComboBox.height)
                                    visible: SystemProperties.hasDesktopEnvironment
                                    Label { id: uiDmLbl; anchors.left: parent.left; anchors.right: uiDisplayModeComboBox.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("GUI display mode"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    AutoResizingComboBox {
                                        id: uiDisplayModeComboBox
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        visible: SystemProperties.hasDesktopEnvironment
                                        maximumWidth: 210; textRole: "text"; height: 36; font.pixelSize: 13
                                        background: Rectangle {
                                            radius: 9; color: uiDisplayModeComboBox.hovered ? "#222A35" : "#181E27"
                                            border.width: uiDisplayModeComboBox.activeFocus ? 2 : 1
                                            border.color: uiDisplayModeComboBox.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                        }
                                        Component.onCompleted: {
                                            if (!visible) return
                                            var saved = StreamingPreferences.uiDisplayMode; currentIndex = 0
                                            for (var i = 0; i < uiDisplayModeListModel.count; i++) {
                                                if (saved === uiDisplayModeListModel.get(i).val) { currentIndex = i; break }
                                            }
                                            activated(currentIndex)
                                        }
                                        model: ListModel {
                                            id: uiDisplayModeListModel
                                            ListElement { text: qsTr("Windowed");   val: StreamingPreferences.UI_WINDOWED }
                                            ListElement { text: qsTr("Maximized");  val: StreamingPreferences.UI_MAXIMIZED }
                                            ListElement { text: qsTr("Fullscreen"); val: StreamingPreferences.UI_FULLSCREEN }
                                        }
                                        onActivated: StreamingPreferences.uiDisplayMode = uiDisplayModeListModel.get(currentIndex).val
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(cwLbl.height, 28)
                                    Label { id: cwLbl; anchors.left: parent.left; anchors.right: connectionWarningsCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Show connection quality warnings"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    CheckBox {
                                        id: connectionWarningsCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.connectionWarnings
                                        onCheckedChanged: StreamingPreferences.connectionWarnings = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: connectionWarningsCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: connectionWarningsCheck.activeFocus ? 2 : 1
                                            border.color: connectionWarningsCheck.activeFocus ? "#FFFFFF" : (connectionWarningsCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: connectionWarningsCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(cfgLbl.height, 28)
                                    Label { id: cfgLbl; anchors.left: parent.left; anchors.right: configurationWarningsCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Show configuration warnings"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    CheckBox {
                                        id: configurationWarningsCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.configurationWarnings
                                        onCheckedChanged: StreamingPreferences.configurationWarnings = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: configurationWarningsCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: configurationWarningsCheck.activeFocus ? 2 : 1
                                            border.color: configurationWarningsCheck.activeFocus ? "#FFFFFF" : (configurationWarningsCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: configurationWarningsCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF"; visible: SystemProperties.hasDiscordIntegration }

                                Item {
                                    width: parent.width; height: Math.max(drpTextCol.height, 28)
                                    visible: SystemProperties.hasDiscordIntegration
                                    Column {
                                        id: drpTextCol
                                        anchors.left: parent.left; anchors.right: discordPresenceCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Discord Rich Presence integration"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Updates your Discord status to display the name of the game you're streaming."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: discordPresenceCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.richPresence
                                        onCheckedChanged: StreamingPreferences.richPresence = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: discordPresenceCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: discordPresenceCheck.activeFocus ? 2 : 1
                                            border.color: discordPresenceCheck.activeFocus ? "#FFFFFF" : (discordPresenceCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: discordPresenceCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(kaTextCol.height, 28)
                                    Column {
                                        id: kaTextCol
                                        anchors.left: parent.left; anchors.right: keepAwakeCheck.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Keep the display awake while streaming"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Prevents the screensaver from starting or the display from going to sleep while streaming."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: keepAwakeCheck
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.keepAwake
                                        onCheckedChanged: StreamingPreferences.keepAwake = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: keepAwakeCheck.checked ? "#2ECC40" : "#30363D"
                                            border.width: keepAwakeCheck.activeFocus ? 2 : 1
                                            border.color: keepAwakeCheck.activeFocus ? "#FFFFFF" : (keepAwakeCheck.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: keepAwakeCheck.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }
                            }
                        }

                        // Software Update Card (GitHub evo branch)
                        Rectangle {
                            width: parent.width; height: updateCardCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: updateCardCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 10

                                Item {
                                    width: parent.width
                                    height: Math.max(updateInfoCol.height, updateBtnRow.height)

                                    Column {
                                        id: updateInfoCol
                                        anchors.left: parent.left
                                        anchors.right: updateBtnRow.left
                                        anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 3

                                        Label {
                                            width: parent.width
                                            text: qsTr("Software Update")
                                            font.pixelSize: 14
                                            font.weight: Font.DemiBold
                                            color: "#F9FAFB"
                                        }
                                        Label {
                                            width: parent.width
                                            text: qsTr("Current: v%1 • %2 • Playragnarok/moonlight-qt (evo)")
                                                  .arg(AutoUpdateChecker.currentVersion)
                                                  .arg(AutoUpdateChecker.platformLabel)
                                            font.pixelSize: 11
                                            color: "#9CA3AF"
                                            wrapMode: Text.WordWrap
                                        }
                                        Label {
                                            width: parent.width
                                            visible: AutoUpdateChecker.statusMessage.length > 0
                                            text: AutoUpdateChecker.statusMessage
                                            font.pixelSize: 11
                                            color: AutoUpdateChecker.errorMessage.length > 0
                                                   ? "#F87171"
                                                   : (AutoUpdateChecker.updateAvailable ? "#86EFAC" : "#9CA3AF")
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    Row {
                                        id: updateBtnRow
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        AbstractButton {
                                            id: checkUpdateBtn
                                            enabled: !AutoUpdateChecker.checking && !AutoUpdateChecker.downloading && !AutoUpdateChecker.installing
                                            width: checkUpdateLbl.implicitWidth + 24
                                            height: 34
                                            hoverEnabled: true
                                            onClicked: AutoUpdateChecker.checkForUpdates()

                                            background: Rectangle {
                                                radius: 9
                                                color: checkUpdateBtn.hovered ? "#28FFFFFF" : "#18FFFFFF"
                                                border.width: 1
                                                border.color: "#33FFFFFF"
                                            }
                                            contentItem: Label {
                                                id: checkUpdateLbl
                                                text: AutoUpdateChecker.checking ? qsTr("Checking...") : qsTr("Check Updates")
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                color: "#E5E7EB"
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                            }
                                        }

                                        AbstractButton {
                                            id: openUpdateDialogBtn
                                            visible: AutoUpdateChecker.updateAvailable
                                            width: openUpdateLbl.implicitWidth + 24
                                            height: 34
                                            hoverEnabled: true
                                            onClicked: window.openUpdateDialog()

                                            background: Rectangle {
                                                radius: 9
                                                color: openUpdateDialogBtn.hovered ? "#2ECC40" : "#1D9B35"
                                                border.width: 1
                                                border.color: "#662ECC40"
                                            }
                                            contentItem: Label {
                                                id: openUpdateLbl
                                                text: qsTr("Update v%1").arg(AutoUpdateChecker.latestVersion)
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
                    }

                    // ============================================================
                    // TAB 5: ADVANCED & NETWORK
                    // ============================================================
                    Column {
                        width: contentColumn.width
                        spacing: 14
                        visible: settingsPage.activeCategory === 5

                        // Video Pipeline Card
                        Rectangle {
                            width: parent.width; height: advVideoCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: advVideoCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 14

                                Label { text: qsTr("Video Pipeline"); font.pixelSize: 12; font.bold: true; color: "#86EFAC" }

                                Item {
                                    width: parent.width; height: Math.max(decLbl.height, decoderComboBox.height)
                                    Label { id: decLbl; anchors.left: parent.left; anchors.right: decoderComboBox.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Video decoder"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    AutoResizingComboBox {
                                        id: decoderComboBox
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        maximumWidth: 225; textRole: "text"; height: 36; font.pixelSize: 13
                                        background: Rectangle {
                                            radius: 9; color: decoderComboBox.hovered ? "#222A35" : "#181E27"
                                            border.width: decoderComboBox.activeFocus ? 2 : 1
                                            border.color: decoderComboBox.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                        }
                                        Component.onCompleted: {
                                            var saved = StreamingPreferences.videoDecoderSelection; currentIndex = 0
                                            for (var i = 0; i < decoderListModel.count; i++) {
                                                if (saved === decoderListModel.get(i).val) { currentIndex = i; break }
                                            }
                                            activated(currentIndex)
                                        }
                                        model: ListModel {
                                            id: decoderListModel
                                            ListElement { text: qsTr("Automatic (Recommended)"); val: StreamingPreferences.VDS_AUTO }
                                            ListElement { text: qsTr("Force software decoding"); val: StreamingPreferences.VDS_FORCE_SOFTWARE }
                                            ListElement { text: qsTr("Force hardware decoding"); val: StreamingPreferences.VDS_FORCE_HARDWARE }
                                        }
                                        onActivated: { if (enabled) StreamingPreferences.videoDecoderSelection = decoderListModel.get(currentIndex).val }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(codLbl.height, codecComboBox.height)
                                    Label { id: codLbl; anchors.left: parent.left; anchors.right: codecComboBox.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Video codec"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    AutoResizingComboBox {
                                        id: codecComboBox
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        maximumWidth: 225; textRole: "text"; height: 36; font.pixelSize: 13
                                        background: Rectangle {
                                            radius: 9; color: codecComboBox.hovered ? "#222A35" : "#181E27"
                                            border.width: codecComboBox.activeFocus ? 2 : 1
                                            border.color: codecComboBox.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                        }
                                        Component.onCompleted: {
                                            var saved = StreamingPreferences.videoCodecConfig; currentIndex = 0
                                            for (var i = 0; i < codecListModel.count; i++) {
                                                if (saved === codecListModel.get(i).val) { currentIndex = i; break }
                                            }
                                            activated(currentIndex)
                                        }
                                        model: ListModel {
                                            id: codecListModel
                                            ListElement { text: qsTr("Automatic (Recommended)"); val: StreamingPreferences.VCC_AUTO }
                                            ListElement { text: qsTr("H.264");                   val: StreamingPreferences.VCC_FORCE_H264 }
                                            ListElement { text: qsTr("HEVC (H.265)");            val: StreamingPreferences.VCC_FORCE_HEVC }
                                            ListElement { text: qsTr("AV1");                     val: StreamingPreferences.VCC_FORCE_AV1 }
                                        }
                                        onActivated: { if (enabled) StreamingPreferences.videoCodecConfig = codecListModel.get(currentIndex).val }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF"; visible: SystemProperties.isDarwin }

                                Item {
                                    width: parent.width; height: Math.max(rndLbl.height, rendererComboBox.height)
                                    visible: SystemProperties.isDarwin
                                    Label { id: rndLbl; anchors.left: parent.left; anchors.right: rendererComboBox.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Renderer"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                    AutoResizingComboBox {
                                        id: rendererComboBox
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        visible: SystemProperties.isDarwin
                                        maximumWidth: 225; textRole: "text"; height: 36; font.pixelSize: 13
                                        background: Rectangle {
                                            radius: 9; color: rendererComboBox.hovered ? "#222A35" : "#181E27"
                                            border.width: rendererComboBox.activeFocus ? 2 : 1
                                            border.color: rendererComboBox.activeFocus ? "#2ECC40" : "#2EFFFFFF"
                                        }
                                        Component.onCompleted: {
                                            var saved = StreamingPreferences.rendererSelection; currentIndex = 0
                                            for (var i = 0; i < rendererListModel.count; i++) {
                                                if (saved === rendererListModel.get(i).val) { currentIndex = i; break }
                                            }
                                            activated(currentIndex)
                                        }
                                        model: ListModel {
                                            id: rendererListModel
                                            ListElement { text: qsTr("Automatic (Recommended)");    val: StreamingPreferences.RS_AUTO }
                                            ListElement { text: "Vulkan";                            val: StreamingPreferences.RS_VULKAN }
                                            ListElement { text: "Metal";                             val: StreamingPreferences.RS_METAL }
                                            ListElement { text: "AVSampleBufferDisplayLayer";        val: StreamingPreferences.RS_AVSBDL }
                                        }
                                        onActivated: StreamingPreferences.rendererSelection = rendererListModel.get(currentIndex).val
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(y444TextCol.height, 28)
                                    Column {
                                        id: y444TextCol
                                        anchors.left: parent.left; anchors.right: enableYUV444.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Enable YUV 4:4:4"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label {
                                            width: parent.width
                                            text: enableYUV444.enabled
                                                  ? qsTr("Good for streaming desktop and text-heavy games, but not recommended for fast-paced games.")
                                                  : qsTr("YUV 4:4:4 is not supported on this PC.")
                                            font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap
                                        }
                                    }
                                    CheckBox {
                                        id: enableYUV444
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.enableYUV444
                                        onCheckedChanged: {
                                            if (StreamingPreferences.enableYUV444 != checked) {
                                                StreamingPreferences.enableYUV444 = checked
                                                if (StreamingPreferences.autoAdjustBitrate) {
                                                    StreamingPreferences.bitrateKbps = StreamingPreferences.getDefaultBitrate(StreamingPreferences.width,
                                                                                                                              StreamingPreferences.height,
                                                                                                                              StreamingPreferences.fps,
                                                                                                                              StreamingPreferences.enableYUV444);
                                                    slider.value = StreamingPreferences.bitrateKbps
                                                }
                                            }
                                        }
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: enableYUV444.checked ? "#2ECC40" : "#30363D"
                                            border.width: enableYUV444.activeFocus ? 2 : 1
                                            border.color: enableYUV444.activeFocus ? "#FFFFFF" : (enableYUV444.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: enableYUV444.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(ubTextCol.height, 28)
                                    Column {
                                        id: ubTextCol
                                        anchors.left: parent.left; anchors.right: unlockBitrate.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Unlock bitrate limit (Experimental)"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("This unlocks extremely high video bitrates for use with Sunshine hosts. It should only be used when streaming over an Ethernet LAN connection."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: unlockBitrate
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.unlockBitrate
                                        onCheckedChanged: {
                                            StreamingPreferences.unlockBitrate = checked
                                            StreamingPreferences.bitrateKbps = Math.min(StreamingPreferences.bitrateKbps, slider.to)
                                            slider.value = StreamingPreferences.bitrateKbps
                                        }
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: unlockBitrate.checked ? "#2ECC40" : "#30363D"
                                            border.width: unlockBitrate.activeFocus ? 2 : 1
                                            border.color: unlockBitrate.activeFocus ? "#FFFFFF" : (unlockBitrate.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: unlockBitrate.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }
                            }
                        }

                        // Network & Discovery Card
                        Rectangle {
                            width: parent.width; height: advNetCol.height + 36
                            radius: 14; color: "#C411161D"; border.width: 1; border.color: "#22FFFFFF"; clip: true

                            Column {
                                id: advNetCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: 18
                                spacing: 14

                                Label { text: qsTr("Network & Discovery"); font.pixelSize: 12; font.bold: true; color: "#86EFAC" }

                                Item {
                                    width: parent.width; height: Math.max(mdnsTextCol.height, 28)
                                    Column {
                                        id: mdnsTextCol
                                        anchors.left: parent.left; anchors.right: enableMdns.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Automatically find PCs on the local network (Recommended)"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Uses mDNS to automatically discover compatible Sunshine and GameStream hosts."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: enableMdns
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.enableMdns
                                        onCheckedChanged: {
                                            if (StreamingPreferences.enableMdns != checked) {
                                                StreamingPreferences.enableMdns = checked
                                                if (window.pollingActive) {
                                                    ComputerManager.stopPollingAsync()
                                                    ComputerManager.startPolling()
                                                }
                                            }
                                        }
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: enableMdns.checked ? "#2ECC40" : "#30363D"
                                            border.width: enableMdns.activeFocus ? 2 : 1
                                            border.color: enableMdns.activeFocus ? "#FFFFFF" : (enableMdns.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: enableMdns.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: "#18FFFFFF" }

                                Item {
                                    width: parent.width; height: Math.max(dnbTextCol.height, 28)
                                    Column {
                                        id: dnbTextCol
                                        anchors.left: parent.left; anchors.right: detectNetworkBlocking.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Label { width: parent.width; text: qsTr("Automatically detect blocked connections (Recommended)"); font.pixelSize: 14; font.weight: Font.DemiBold; color: "#F9FAFB"; wrapMode: Text.WordWrap }
                                        Label { width: parent.width; text: qsTr("Checks whether required Moonlight ports are blocked when adding a PC fails."); font.pixelSize: 11; color: "#9CA3AF"; wrapMode: Text.WordWrap }
                                    }
                                    CheckBox {
                                        id: detectNetworkBlocking
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 48; height: 26; padding: 0
                                        checked: StreamingPreferences.detectNetworkBlocking
                                        onCheckedChanged: StreamingPreferences.detectNetworkBlocking = checked
                                        contentItem: Item {}
                                        indicator: Rectangle {
                                            width: 48; height: 26; radius: 13
                                            color: detectNetworkBlocking.checked ? "#2ECC40" : "#30363D"
                                            border.width: detectNetworkBlocking.activeFocus ? 2 : 1
                                            border.color: detectNetworkBlocking.activeFocus ? "#FFFFFF" : (detectNetworkBlocking.checked ? "#662ECC40" : "#44FFFFFF")
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Rectangle { width: 20; height: 20; radius: 10; y: 3; x: detectNetworkBlocking.checked ? 25 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
