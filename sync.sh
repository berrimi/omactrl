#!/bin/bash
# Keeps a patched clone of omarchy.menu in step with the packaged one.
set -euo pipefail

src="${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/menu"
id="${USER:-$(id -un)}.menu"
dst="$HOME/.config/omarchy/plugins/$id"
marker="$dst/.readline-keys"

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/menu-readline-keys.lock"
flock -n 9 || exit 0

notify() { notify-send "Menu readline keys" "$1" || true; }

# Never touch a menu clone you made yourself.
if [[ -d $dst && ! -f $marker ]]; then
  notify "$id already exists and isn't managed by this plugin."
  exit 0
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

sed -E \
  -e 's/(event\.key === Qt\.Key_Up)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_P)) {/' \
  -e 's/(event\.key === Qt\.Key_Down)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_N)) {/' \
  -e 's/(event\.key === Qt\.Key_Enter) \|\|/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_M) ||/' \
  "$src/Menu.qml" >"$tmp"

# All three edits must land, or fall back to the stock menu.
for key in P N M; do
  if ! grep -q "event.key === Qt.Key_$key)" "$tmp"; then
    if [[ -d $dst ]]; then
      omarchy plugin remove "$id" --yes
      omarchy restart shell
    fi
    notify "Menu code changed; patch not applied. Using the stock menu."
    exit 1
  fi
done

# Third-party plugins are on only while shell.json lists them. A plugins[]
# record keeps the clone on when its icon is taken off the bar.
cfg="$HOME/.config/omarchy/shell.json"
pinned() { jq -e --arg id "$id" 'any(.plugins[]?; .id == $id)' "$cfg" >/dev/null 2>&1; }
pin() {
  local out
  out=$(jq --arg id "$id" '.plugins = ((.plugins // []) + [{id: $id}])' "$cfg")
  printf '%s\n' "$out" >"$cfg"
}

# Already up to date?
if [[ -d $dst ]] && pinned && cmp -s "$tmp" "$dst/Menu.qml" &&
  cmp -s "$src/MenuModel.js" "$dst/MenuModel.js" &&
  cmp -s "$src/BarWidget.qml" "$dst/BarWidget.qml"; then
  exit 0
fi

for _ in {1..100}; do
  omarchy-shell shell ping >/dev/null 2>&1 && break
  sleep 0.2
done

if [[ ! -d $dst ]]; then
  omarchy plugin clone omarchy.menu
  touch "$marker"
fi

cp "$src/MenuModel.js" "$src/BarWidget.qml" "$dst/"
cp "$tmp" "$dst/Menu.qml"
pinned || pin
omarchy restart shell
