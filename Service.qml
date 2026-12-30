import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Item {
  id: root

  readonly property string lua: decodeURIComponent(Qt.resolvedUrl("omactrl.lua").toString().replace("file://", ""))
  // Tells a late stop() from an older instance apart from this one.
  readonly property string token: Date.now() + "-" + Math.floor(Math.random() * 1000000000)

  property int attempts: 0
  property bool again: false // asked to load while a load was still running

  function start() {
    attempts = 0
    retry.stop()
    if (loader.running) again = true
    else loader.running = true
  }

  function finished(output) {
    if (again) {
      again = false
      retry.restart()
    } else if (output !== "ok") {
      attempts += 1
      if (attempts < 5) retry.restart()
      else Quickshell.execDetached(["notify-send", "OmaCtrl: keys not loaded",
        "Hyprland did not accept them. Run: omarchy restart shell"])
    }
  }

  // hyprctl prints "ok" only when the Lua ran without errors.
  Process {
    id: loader
    command: ["hyprctl", "eval", "dofile([==[" + root.lua + "]==]) omactrl.start('" + root.token + "')"]
    stdout: StdioCollector {
      onStreamFinished: root.finished(text.trim())
    }
  }

  Timer {
    id: retry
    interval: 2000
    onTriggered: loader.running = true
  }

  Component.onCompleted: start()
  Component.onDestruction: Quickshell.execDetached(
    ["hyprctl", "eval", "if omactrl then omactrl.stop('" + token + "') end"])

  // A Hyprland config reload drops everything loaded with eval.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded") root.start()
    }
  }
}
