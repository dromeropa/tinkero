import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// The shell's own start. In a session that has shown its desktop before, as at a
// shell restart, the last wallpaper is held on screen until the background
// service draws it. A session's first start is covered by startup-cover.qml,
// which is told here when to reveal the desktop; the session is marked then.
Item {
  id: root

  property var host: null
  property bool cover: true
  readonly property string sessionId: Quickshell.env("OMARCHY_SESSION_ID") || Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
  readonly property bool sessionConsumed: sessionId !== "" && String(sessionMarker.text() || "").trim() === sessionId
  property bool startupPending: !sessionConsumed
  readonly property bool desktopReady: !host || (!host.pluginReloading && (!host.pluginRegistry || !host.pluginRegistry.scanning) && (!("bar" in host) || !!host.bar))
  readonly property string startupBackgroundPath: Quickshell.env("OMARCHY_STARTUP_BACKGROUND")
  property string coverBackground: sessionConsumed && !Util.isVideoPath(startupBackgroundPath) ? startupBackgroundPath : ""
  readonly property var backgroundService: host && host.services ? host.firstPartyServiceFor("omarchy.background") : null
  readonly property bool backgroundReady: !!backgroundService && !backgroundService.suspended && backgroundService.ready !== false

  function finishStartup() {
    if (!cover) return
    var registry = host ? host.pluginRegistry : null
    var backgroundId = registry ? registry.resolveEnabledId("omarchy.background") : ""
    var disabled = registry && registry.installedPlugins[backgroundId] && !registry.isEnabled(backgroundId)
    if (!backgroundReady && !disabled) return
    cover = false
    revealStartup()
  }

  function revealStartup() {
    if (!startupPending || startupRevealing || cover || !desktopReady || startupReadyFrames < 2) return
    startupRevealing = true
    // A cover not listening yet gets the reveal once it connects (startupCover).
    if (!startupCover.send("reveal") && (startupCoverSeen || startupCoverTries > startupCoverMaxTries)) endStartup()
  }

  function endStartup() {
    startupRevealing = false
    startupPending = false
    sessionMarker.setText(sessionId + "\n")
  }

  onDesktopReadyChanged: revealStartup()

  // startup-cover.qml covers the screen from before this shell has loaded
  // until the reveal. It fades out when told, quitting once it has, which
  // ends the startup. Without it, the startup ends at the reveal.
  property bool startupRevealing: false
  // Frames drawn since the desktop became ready, so the reveal shows it whole.
  property int startupReadyFrames: 0
  property bool startupCoverSeen: false
  property int startupCoverTries: 0
  readonly property int startupCoverMaxTries: 20

  FrameAnimation {
    running: root.startupPending && root.desktopReady && root.startupReadyFrames < 2
    onTriggered: {
      root.startupReadyFrames += 1
      if (root.startupReadyFrames === 2) root.revealStartup()
    }
  }

  Socket {
    id: startupCover
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/startup-cover.sock"

    function send(line) {
      if (!connected) return false
      write(line + "\n")
      flush()
      return true
    }

    onConnectionStateChanged: {
      if (connected) {
        root.startupCoverSeen = true
        if (root.startupRevealing) send("reveal")
      } else if (root.startupRevealing && root.startupCoverSeen) {
        root.endStartup()
      }
    }
  }

  // The cover starts with this shell, so it may not be listening yet. Each
  // try that finds nothing logs a socket warning. The tick after the last try
  // gives it time to answer; with no cover by then, a reveal has none to tell.
  Timer {
    interval: 100
    repeat: true
    triggeredOnStart: true
    running: root.startupPending && !root.startupCoverSeen && root.startupCoverTries <= root.startupCoverMaxTries
    onTriggered: {
      root.startupCoverTries += 1
      if (root.startupCoverTries <= root.startupCoverMaxTries) startupCover.connected = true
      else if (root.startupRevealing) root.endStartup()
    }
  }

  onBackgroundReadyChanged: finishStartup()
  Connections {
    target: root.host && root.host.pluginRegistry ? root.host.pluginRegistry : null
    function onPluginsChanged() { root.finishStartup() }
  }

  // A missing wallpaper or failed plugin must not leave applications hidden.
  Timer {
    interval: 10000
    running: root.startupPending
    onTriggered: {
      root.cover = false
      root.endStartup()
    }
  }

  // The session whose desktop has been revealed. A shell restart shares it; a
  // new login does not. omarchy-launch-shell reads it too, and starts
  // startup-cover.qml for a session that is not the one named here.
  FileView {
    id: sessionMarker
    path: Quickshell.env("HOME") + "/.local/state/omarchy/background-intro.session-id"
    blockLoading: true
    watchChanges: false
    printErrors: false
  }

  Process {
    id: startupBackground
    command: ["readlink", "-f", Quickshell.env("HOME") + "/.local/state/omarchy/current/background"]
    stdout: StdioCollector { id: startupBackgroundOut }
    onExited: function(exitCode) {
      var path = String(startupBackgroundOut.text || "").trim()
      if (exitCode === 0 && root.cover && !root.startupPending && !Util.isVideoPath(path))
        root.coverBackground = path
    }
  }

  Component.onCompleted: {
    if (!startupBackgroundPath && !startupPending) startupBackground.running = true
    finishStartup()
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      required property var modelData
      screen: modelData
      visible: root.cover && !root.startupPending
      // Transparent, with the color painted inside: under an opaque window the
      // background service's own would not be drawn, and show black at first.
      color: "transparent"
      mask: Region {}
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "omarchy-background"

      Rectangle {
        anchors.fill: parent
        color: Commons.Color.background
      }

      Image {
        anchors.fill: parent
        source: root.cover && root.coverBackground ? Util.fileUrl(root.coverBackground) : ""
        sourceSize: Qt.size(Math.ceil((parent.width || modelData.width) * modelData.devicePixelRatio),
                            Math.ceil((parent.height || modelData.height) * modelData.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
      }
    }
  }
}
