import QtQuick 2.9
import StreamingPreferences 1.0

Item {
    id: bgRoot
    property bool animationsRunning: true

    readonly property int bgType: StreamingPreferences.backgroundType
    readonly property string bgSource: StreamingPreferences.backgroundSource
    readonly property bool isAnimatedCustom: bgType === StreamingPreferences.BG_CUSTOM_IMAGE &&
                                             StreamingPreferences.isAnimatedImageFile(bgSource)

    // Base dark canvas
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0B0F12" }
            GradientStop { position: 0.55; color: "#11161C" }
            GradientStop { position: 1.0; color: "#090C0F" }
        }
    }

    // Mode 1: Xbox Dynamic Motes (Animated floating glowing emerald/teal orbs)
    Item {
        id: xboxMotesLayer
        anchors.fill: parent
        visible: bgType === StreamingPreferences.BG_XBOX_MOTES ||
                 (bgType === StreamingPreferences.BG_CUSTOM_IMAGE && bgSource === "")
        clip: true

        // Subtle ambient corner glow
        Rectangle {
            width: parent.width * 0.75
            height: width
            radius: width / 2
            x: -width * 0.25
            y: -height * 0.35
            color: "#18107C10"
        }

        Rectangle {
            width: parent.width * 0.65
            height: width
            radius: width / 2
            x: parent.width * 0.55
            y: parent.height * 0.45
            color: "#141DB954"
        }

        Repeater {
            model: [
                { sizeFactor: 0.42, baseX: 0.12, baseY: 0.20, dx: 0.08, dy: 0.06, dur: 11000, col1: "#2A107C10", col2: "#0E22C55E" },
                { sizeFactor: 0.34, baseX: 0.68, baseY: 0.15, dx: -0.07, dy: 0.08, dur: 13500, col1: "#2416A34A", col2: "#0C10B981" },
                { sizeFactor: 0.48, baseX: 0.38, baseY: 0.58, dx: 0.06, dy: -0.09, dur: 15000, col1: "#22107C10", col2: "#0C34D399" },
                { sizeFactor: 0.28, baseX: 0.80, baseY: 0.68, dx: -0.09, dy: -0.05, dur: 9800,  col1: "#2822C55E", col2: "#10059669" },
                { sizeFactor: 0.24, baseX: 0.20, baseY: 0.75, dx: 0.05, dy: -0.07, dur: 12200, col1: "#2210B981", col2: "#0A22C55E" }
            ]

            delegate: Item {
                id: moteOrb
                property real px: 0.0
                property real py: 0.0
                property real wRef: Math.max(bgRoot.width, bgRoot.height)
                width: wRef * modelData.sizeFactor
                height: width
                x: bgRoot.width * (modelData.baseX + modelData.dx * px) - width / 2
                y: bgRoot.height * (modelData.baseY + modelData.dy * py) - height / 2

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: modelData.col1
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.62
                    height: width
                    radius: width / 2
                    color: modelData.col2
                }

                SequentialAnimation on px {
                    loops: Animation.Infinite
                    running: bgRoot.animationsRunning && xboxMotesLayer.visible
                    NumberAnimation { from: 0.0; to: 1.0; duration: modelData.dur; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.0; to: 0.0; duration: modelData.dur; easing.type: Easing.InOutSine }
                }

                SequentialAnimation on py {
                    loops: Animation.Infinite
                    running: bgRoot.animationsRunning && xboxMotesLayer.visible
                    NumberAnimation { from: 0.0; to: 1.0; duration: modelData.dur * 1.15; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.0; to: 0.0; duration: modelData.dur * 1.15; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    // Mode 2: Xbox Dynamic Waves (Animated diagonal aurora ribbons)
    Item {
        id: xboxWavesLayer
        anchors.fill: parent
        visible: bgType === StreamingPreferences.BG_XBOX_WAVES
        clip: true

        Repeater {
            model: [
                { yFactor: 0.25, angleBase: -14, amp: 45, dur: 9000, colTop: "#00107C10", colMid: "#3022C55E", colBot: "#00107C10" },
                { yFactor: 0.52, angleBase: -9,  amp: 55, dur: 12000, colTop: "#00059669", colMid: "#2610B981", colBot: "#00059669" },
                { yFactor: 0.78, angleBase: -18, amp: 40, dur: 10500, colTop: "#00107C10", colMid: "#224ADE80", colBot: "#00107C10" }
            ]

            delegate: Rectangle {
                id: waveBand
                property real wavePhase: -1.0
                width: bgRoot.width * 1.5
                height: Math.max(140, bgRoot.height * 0.28)
                x: -bgRoot.width * 0.25
                y: bgRoot.height * modelData.yFactor - height / 2 + (modelData.amp * wavePhase)
                rotation: modelData.angleBase + (3.0 * wavePhase)
                antialiasing: true
                gradient: Gradient {
                    GradientStop { position: 0.0; color: modelData.colTop }
                    GradientStop { position: 0.5; color: modelData.colMid }
                    GradientStop { position: 1.0; color: modelData.colBot }
                }

                SequentialAnimation on wavePhase {
                    loops: Animation.Infinite
                    running: bgRoot.animationsRunning && xboxWavesLayer.visible
                    NumberAnimation { from: -1.0; to: 1.0; duration: modelData.dur; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.0; to: -1.0; duration: modelData.dur; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    // Mode 4a: Custom Static Image (PNG, JPG, BMP, SVG, static WebP)
    Image {
        id: customStaticImage
        anchors.fill: parent
        visible: bgType === StreamingPreferences.BG_CUSTOM_IMAGE && !bgRoot.isAnimatedCustom && bgSource !== "" && status === Image.Ready
        source: (bgType === StreamingPreferences.BG_CUSTOM_IMAGE && !bgRoot.isAnimatedCustom) ? bgSource : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }

    // Mode 4b: Custom Animated Image (GIF, Animated WebP, APNG)
    AnimatedImage {
        id: customAnimatedImage
        anchors.fill: parent
        visible: bgRoot.isAnimatedCustom && bgSource !== "" && status === AnimatedImage.Ready
        source: bgRoot.isAnimatedCustom ? bgSource : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        cache: false
        playing: visible && bgRoot.animationsRunning
        paused: !bgRoot.animationsRunning
    }

    // User-configurable dark dimming scrim for readability over custom/animated backgrounds
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: bgType === StreamingPreferences.BG_CUSTOM_IMAGE && bgSource !== ""
                 ? (StreamingPreferences.backgroundDim / 100.0)
                 : 0.0
    }

    // Subtle top/bottom Xbox vignette for header & card legibility
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#70080A0D" }
            GradientStop { position: 0.18; color: "#14080A0D" }
            GradientStop { position: 0.85; color: "#14080A0D" }
            GradientStop { position: 1.0; color: "#66080A0D" }
        }
    }
}
