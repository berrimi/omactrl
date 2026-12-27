import QtQuick
import Quickshell

Item {
  readonly property string dir: decodeURIComponent(Qt.resolvedUrl(".").toString().replace("file://", "")).replace(/\/$/, "")

  // Read at startup: the files may be gone by the time this is destroyed.
  Component.onCompleted: Quickshell.execDetached(["setsid", "bash", dir + "/sync.sh"])

  // Also fires when the shell restarts, so the helper checks what really happened.
  // It runs from the menu copy because removing the plugin deletes this folder.
  Component.onDestruction: Quickshell.execDetached(["setsid", "bash", "-c", cleanup, "cleanup", dir])

  readonly property string cleanup: `
    p="$HOME/.config/omarchy/plugins"
    for f in "$p/\${USER:-$(id -un)}.menu-omactrl" "$p/.omactrl-backup"; do
      [[ -f $f/.omactrl-helper ]] && exec bash "$f/.omactrl-helper" cleanup "$1"
    done
  `
}
