import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string dir: decodeURIComponent(Qt.resolvedUrl(".").toString().replace("file://", "")).replace(/\/$/, "")

  // Held in memory, because removing the plugin deletes the file before
  // cleanup runs. Nothing is ever executed from anywhere but this folder.
  property string script: ""

  FileView {
    id: source
    path: root.dir + "/sync.sh"
    blockLoading: true
  }

  Component.onCompleted: {
    script = source.text()
    Quickshell.execDetached(["setsid", "bash", dir + "/sync.sh"])
  }

  // Also fires on every plugin reload, so the script checks what really happened.
  Component.onDestruction: {
    if (script) Quickshell.execDetached(["setsid", "bash", "-c", script, "omactrl", "cleanup", dir])
  }
}
