import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The startup cover: the theme's background, the mark and a progress bar, from Hyprland's
// first frame until the desktop is ready. omarchy-launch-shell starts this small
// instance ahead of a session's first shell, whose plugins and services take a
// second or more to load. The shell (BackgroundIntro.qml) says over the socket
// below when to reveal the desktop; this fills its bar and fades out then, and
// quits, which tells the shell the reveal is over. It fades out after 10 seconds
// whatever the shell does.
ShellRoot {
  id: root

  // Fake progress, as nothing reports how far startup has got: it picks up
  // within half a second, then slows as it nears 95%, which only the reveal
  // passes. The shell is often ready a second or so after this shows, by when
  // the bar is near 90%.
  readonly property real fakeProgress: {
    const t = clock.elapsedTime / 0.5
    return 0.95 * (1 - (1 + t) * Math.exp(-t))
  }
  // How far the reveal has filled the rest of the bar.
  property real finish: 0
  readonly property real progress: fakeProgress + (1 - fakeProgress) * finish
  property real coverOpacity: 1

  FrameAnimation {
    id: clock
    running: !Style.reduceMotion
  }

  SequentialAnimation {
    id: reveal

    NumberAnimation {
      target: root
      property: "finish"
      to: 1
      duration: Style.duration(200)
      easing.type: Easing.OutQuad
    }

    NumberAnimation {
      target: root
      property: "coverOpacity"
      to: 0
      duration: Style.duration(420)
      easing.type: Easing.OutCubic
    }

    ScriptAction {
      script: Qt.quit()
    }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      required property var modelData

      screen: modelData
      visible: false
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "omarchy-background"

      // No pointer over the startup cover: the cover takes the pointer, which
      // also keeps clicks off the desktop it hides.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.BlankCursor
      }

      Component.onCompleted: {
        // The first frame must use the theme, not the palette defaults.
        Commons.Color.colorsFile.waitForJob()

        // The MouseArea's cursor applies only once Qt Quick sees the pointer, which
        // at startup comes after Qt has answered the pointer's enter with an arrow.
        // A window cursor set before the window shows is the answer itself; the
        // window is made only after this, as the cover is made visible. Set where
        // Quickshell has it, so the cover still loads where it doesn't.
        if ("cursorShape" in WlrLayershell) WlrLayershell.cursorShape = Qt.BlankCursor
        visible = true
      }

      Rectangle {
        anchors.fill: parent
        color: Commons.Color.splashBackground
        opacity: root.coverOpacity

        // The mark of the desktop's own icon font, as in the bar's menu button.
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: bar.top
          anchors.bottomMargin: 48
          text: "\ue900"
          font.family: "omarchy"
          font.pixelSize: 112
          color: Commons.Color.splashForeground
        }

        Rectangle {
          id: bar
          anchors.centerIn: parent
          width: 300
          height: 10
          color: Qt.tint(Commons.Color.splashBackground, Qt.alpha(Commons.Color.splashForeground, 0.1))

          Rectangle {
            width: Math.max(1, parent.width * root.progress)
            height: parent.height
            color: Commons.Color.splashForeground
          }
        }
      }
    }
  }

  SocketServer {
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/startup-cover.sock"
    handler: Socket {
      parser: SplitParser {
        onRead: data => {
          if (data === "reveal") reveal.start()
        }
      }
    }
  }

  Timer {
    running: true
    interval: 10000
    onTriggered: reveal.start()
  }
}
