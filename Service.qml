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
    exec 9>"\${XDG_RUNTIME_DIR:-/tmp}/menu-readline-keys.lock"
    flock -w 60 9 || exit 0
    id="\${USER:-$(id -un)}.menu"
    plugins="$HOME/.config/omarchy/plugins"
    owned() { [[ -d $1 && ! -L $1 && -f $1/.readline-keys && ! -L $1/.readline-keys ]]; }
    # Put back a copy that an interrupted sync had set aside, only into an empty spot.
    if [[ ! -e $plugins/$id && ! -L $plugins/$id ]] && owned "$plugins/.readline-backup"; then
      mv -T "$plugins/.readline-backup" "$plugins/$id"
    fi
    owned "$plugins/$id" || exit 0
    if [[ -d $1 ]]; then
      # Unreadable config means unknown, not disabled: keep the clone.
      listed=$(jq -r 'if .version == 1 then any(.plugins[]?; .id == "outmane.menu-readline-keys") else "unknown" end' "$HOME/.config/omarchy/shell.json" 2>/dev/null) || exit 0
      [[ $listed == false ]] || exit 0
    fi
    omarchy plugin remove "$id" --yes 9>&-
  `
}
