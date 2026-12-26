#!/bin/bash
# Keeps a patched copy of omarchy.menu. Does nothing unless something changed.
set -euo pipefail

self="outmane.menu-readline-keys"
src="${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/menu"
plugins="$HOME/.config/omarchy/plugins"
id="${USER:-$(id -un)}.menu"
dst="$plugins/$id"
marker="$dst/.readline-keys"
cfg="$HOME/.config/omarchy/shell.json"

# One sync or cleanup at a time. Children get 9>&- so none keeps the lock.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/menu-readline-keys.lock"
flock -w 60 9 || exit 0

stage="" tmpcfg=""
trap 'rm -rf "$stage" "$tmpcfg"' EXIT

wait_shell() {
  for _ in {1..100}; do
    omarchy-shell shell ping >/dev/null 2>&1 9>&- && return
    sleep 0.2
  done
}
notify() { notify-send "Menu Readline Keys: $1" "$2" 9>&- || true; }
die() { notify "$1" "$2"; exit 1; }

[[ -s $cfg ]] && source_cfg="$cfg" || source_cfg="${OMARCHY_PATH:-/usr/share/omarchy}/config/omarchy/shell.json"
jq -e '.version == 1' "$source_cfg" >/dev/null 2>&1 ||
  die "nothing changed" "$source_cfg is not valid. Fix it, then run: omarchy restart shell"

# Removed or disabled while this run was waiting: stop.
jq -e --arg s "$self" 'any(.plugins[]?; .id == $s)' "$source_cfg" >/dev/null || exit 0

if [[ -d $dst && ! -f $marker ]]; then
  die "not installed" "You already have your own menu clone at $dst. Remove it with: omarchy plugin remove $id"
fi

# Changes only when Omarchy's menu files or this script change.
stamp=$({ (cd "$src" && find . -type f -print0 | sort -z | xargs -0 sha256sum); sha256sum <"$0"; } | sha256sum)
old=""
[[ -f $marker ]] && old=$(<"$marker")

rebuilt=0
if [[ $stamp != "$old" ]]; then
  mkdir -p "$plugins"
  stage=$(mktemp -d "$plugins/.readline.XXXXXX")
  cp -aL "$src/." "$stage/"

  sed -i -E \
    -e 's/(event\.key === Qt\.Key_Up)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_P)) {/' \
    -e 's/(event\.key === Qt\.Key_Down)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_N)) {/' \
    -e 's/(event\.key === Qt\.Key_Enter) \|\|/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_M) ||/' \
    "$stage/Menu.qml"

  for key in P N M; do
    if ! grep -q "event.key === Qt.Key_$key)" "$stage/Menu.qml"; then
      [[ -d $dst ]] && omarchy plugin remove "$id" --yes 9>&-
      wait_shell
      die "Ctrl+N/P/M are off" "Omarchy changed how Menu.qml handles keys, so the patch did not apply. You are on the stock menu until this plugin is updated."
    fi
  done

  # Same manifest changes that 'omarchy plugin clone' makes.
  jq --arg id "$id" '.id = $id | .name = "My " + .name
    | if (.barWidget | type) == "object" then .barWidget.displayName = .name else . end
    | .omarchy = ((.omarchy // {}) + {clonedFrom: "omarchy.menu"}) | del(.omarchy.clonePaths)' \
    "$src/manifest.json" >"$stage/manifest.json"
  printf '%s\n' "$stamp" >"$stage/.readline-keys"

  rm -rf "$dst"
  mv "$stage" "$dst"
  rebuilt=1
fi

# Register without 'omarchy plugin clone', which adds the bar icon. An icon that
# is on the bar is pointed at the copy; a removed icon stays removed.
register='
  .plugins = ((.plugins // []) | if any(.[]; .id == $id) then . else . + [{id: $id}] end)
  | if (.bar.layout | type) == "object" then
      .bar.layout |= map_values(if type == "array" then map(
        if . == "omarchy.menu" then $id
        elif type == "object" and .id == "omarchy.menu" then .id = $id
        else . end) else . end)
    else . end
  | .disabledPlugins = ((.disabledPlugins // []) - ["omarchy.menu"] + ["omarchy.menu"])
  | .cloneSourceRestores = ((.cloneSourceRestores // []) - [$id] + [$id])'

# Write atomically, and only if nobody else touched the file meanwhile.
target=$(readlink -f "$cfg" 2>/dev/null) || target="$cfg"
written=0 done_cfg=0
for _ in 1 2 3 4 5; do
  [[ -s $cfg ]] && source_cfg="$cfg"
  before=$(sha256sum <"$source_cfg")
  current=$(jq -S . "$source_cfg") || { sleep 0.3; continue; }
  updated=$(jq -S -e --arg id "$id" "$register" "$source_cfg") || { sleep 0.3; continue; }
  if [[ $updated == "$current" ]]; then done_cfg=1; break; fi
  mkdir -p "$(dirname "$target")"
  tmpcfg=$(mktemp "$target.XXXXXX")
  [[ -f $target ]] && chmod --reference="$target" "$tmpcfg"
  printf '%s\n' "$updated" >"$tmpcfg"
  if [[ $(sha256sum <"$source_cfg") == "$before" ]]; then
    mv "$tmpcfg" "$target"
    written=1 done_cfg=1
    break
  fi
  rm -f "$tmpcfg"
  sleep 0.3
done
((done_cfg)) || die "not finished" "shell.json kept changing, so it was left alone. Run: omarchy restart shell"

((rebuilt || written)) || exit 0

wait_shell
omarchy restart shell 9>&-
wait_shell
if [[ -z $old ]]; then
  ((rebuilt)) && notify "Ctrl+N/P/M are ready" "Open the menu to use them."
else
  ((rebuilt)) && notify "menu re-patched" "Omarchy's menu or this plugin changed. Ctrl+N/P/M were applied to the new version."
fi
exit 0
