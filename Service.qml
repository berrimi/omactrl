import QtQuick
import Quickshell
import Quickshell.Hyprland

Item {
  id: root

  readonly property string lua: decodeURIComponent(Qt.resolvedUrl("omactrl.lua").toString().replace("file://", ""))
  // Tells a late stop() from an older instance apart from this one.
  readonly property string token: Date.now() + "-" + Math.floor(Math.random() * 1000000000)

  function evaluate(code) {
    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  function start() {
    evaluate("dofile([==[" + lua + "]==]) omactrl.start('" + token + "')")
  }

  Component.onCompleted: start()
  Component.onDestruction: evaluate("if omactrl then omactrl.stop('" + token + "') end")

  // A Hyprland config reload drops everything loaded with eval.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded") root.start()
    }
  }
}
