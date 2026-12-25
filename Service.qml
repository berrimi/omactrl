import QtQuick
import Quickshell

Item {
  readonly property string dir: decodeURIComponent(Qt.resolvedUrl(".").toString().replace("file://", "")).replace(/\/$/, "")

  // Read at startup: the files may be gone by the time this is destroyed.
  Component.onCompleted: Quickshell.execDetached(["setsid", "bash", dir + "/sync.sh"])

  // Also fires when the shell restarts, so the script checks what really happened.
  // It is passed inline because removing the plugin deletes its folder.
  Component.onDestruction: Quickshell.execDetached(["setsid", "bash", "-c", cleanup, "cleanup", dir])

  readonly property string cleanup: `
    sleep 3
    id="\${USER:-$(id -un)}.menu"
    dst="$HOME/.config/omarchy/plugins/$id"
    [[ -f $dst/.readline-keys ]] || exit 0
    if [[ -d $1 ]] && jq -e 'any(.plugins[]?; .id == "outmane.menu-readline-keys")' "$HOME/.config/omarchy/shell.json" >/dev/null; then
      exit 0
    fi
    omarchy plugin remove "$id" --yes
  `
}
