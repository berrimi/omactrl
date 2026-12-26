#!/bin/bash
# Keeps a patched copy of omarchy.menu. Does nothing unless something changed.
set -euo pipefail

self="io.github.berrimi.omactrl"
src="${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/menu"
plugins="$HOME/.config/omarchy/plugins"
id="${USER:-$(id -un)}.menu-omactrl"
dst="$plugins/$id"
marker="$dst/.omactrl"
cfg="$HOME/.config/omarchy/shell.json"
# The previous copy lives here until its replacement is in place and registered.
backup="$plugins/.omactrl-backup"

# One sync or cleanup at a time. Children get 9>&- so none keeps the lock.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/omactrl.lock"
flock -w 60 9 || exit 0

stage="" tmpcfg=""
exists() { [[ -e $1 || -L $1 ]]; }
# Ours: a real directory holding our marker. Anything else is never touched.
owned() { [[ -d $1 && ! -L $1 && -f $1/.omactrl && ! -L $1/.omactrl ]]; }

# Settle a leftover backup. Returns 1, changing nothing, if either path is
# not what an interrupted sync would have left.
restore() {
  exists "$backup" || return 0
  owned "$backup" || return 1
  if exists "$dst"; then
    owned "$dst" || return 1
    if [[ -s $marker ]]; then
      # The new copy finished; only retiring the old one was left.
      rm -rf "$backup"
      return 0
    fi
    rm -rf "$dst" # Our own unfinished copy.
  fi
  mv -T "$backup" "$dst"
}
trap 'restore || true; rm -rf "$stage" "$tmpcfg"' EXIT

wait_shell() {
  for _ in {1..100}; do
    omarchy-shell shell ping >/dev/null 2>&1 9>&- && return
    sleep 0.2
  done
}
notify() { notify-send "OmaCtrl: $1" "$2" 9>&- || true; }
die() { notify "$1" "$2"; exit 1; }

# Versions before 0.3 named their copy <username>.menu. If that copy is ours,
# it is replaced below. Anyone else's is never touched.
was_ours() { [[ -d $1 && ! -L $1 && -f $1/.readline-keys ]]; }
legacy_id="${USER:-$(id -un)}.menu"
legacy_dir="$plugins/$legacy_id"
legacy_backup="$plugins/.readline-backup"
legacy=""
if was_ours "$legacy_dir" || { ! exists "$legacy_dir" && was_ours "$legacy_backup"; }; then
  legacy="$legacy_id"
fi

# A run that was killed before it could restore.
if ! restore; then
  wait_shell
  die "recovery stopped" "$dst or $backup is not a copy this plugin made. Both were left alone. Move yours elsewhere, then run: omarchy restart shell"
fi

[[ -s $cfg ]] && source_cfg="$cfg" || source_cfg="${OMARCHY_PATH:-/usr/share/omarchy}/config/omarchy/shell.json"
jq -e '.version == 1' "$source_cfg" >/dev/null 2>&1 ||
  die "nothing changed" "$source_cfg is not valid. Fix it, then run: omarchy restart shell"

# Removed or disabled while this run was waiting: stop.
jq -e --arg s "$self" 'any(.plugins[]?; .id == $s)' "$source_cfg" >/dev/null || exit 0

# A second active copy of the menu would conflict with this one.
for m in "$plugins"/*/manifest.json; do
  [[ -f $m ]] || continue
  other=$(jq -r 'select(.omarchy.clonedFrom == "omarchy.menu") | .id' "$m" 2>/dev/null) || continue
  [[ -n $other && $other != "$id" && $other != "$legacy" ]] || continue
  if jq -e --arg o "$other" '[(.bar.layout // {} | .. | strings), .plugins[]?.id] | index($o)' "$source_cfg" >/dev/null; then
    die "not installed" "Another copy of the menu is active: $other. Remove it with: omarchy plugin remove $other"
  fi
done

if exists "$dst" && ! owned "$dst"; then
  die "not installed" "You already have your own menu clone at $dst. Remove it with: omarchy plugin remove $id"
fi

# Changes only when Omarchy's menu files or this script change.
stamp=$({ (cd "$src" && find . -type f -print0 | sort -z | xargs -0 sha256sum); sha256sum <"$0"; } | sha256sum)
old=""
[[ -f $marker ]] && old=$(<"$marker")

rebuilt=0
if [[ $stamp != "$old" ]]; then
  mkdir -p "$plugins"
  stage=$(mktemp -d "$plugins/.omactrl.XXXXXX")
  cp -aL "$src/." "$stage/"

  sed -i -E \
    -e 's/(event\.key === Qt\.Key_Up)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_P)) {/' \
    -e 's/(event\.key === Qt\.Key_Down)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_N)) {/' \
    -e 's/(event\.key === Qt\.Key_Enter) \|\|/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_M) ||/' \
    "$stage/Menu.qml"

  for key in P N M; do
    if ! grep -q "event.key === Qt.Key_$key)" "$stage/Menu.qml"; then
      [[ -d $dst ]] && omarchy plugin remove "$id" --yes 9>&-
      [[ -n $legacy && -d $legacy_dir ]] && omarchy plugin remove "$legacy" --yes 9>&-
      wait_shell
      die "Ctrl+N/P/M are off" "Omarchy changed how Menu.qml handles keys, so the patch did not apply. You are on the stock menu until this plugin is updated."
    fi
  done

  # Same manifest changes that 'omarchy plugin clone' makes.
  jq --arg id "$id" '.id = $id | .name = "Menu (patched by OmaCtrl)"
    | .description = "Omarchy menu with Ctrl+N/P/M. Managed by OmaCtrl: don\u0027t edit, remove OmaCtrl to get the stock menu."
    | if (.barWidget | type) == "object" then .barWidget.displayName = .name else . end
    | .omarchy = ((.omarchy // {}) + {clonedFrom: "omarchy.menu"}) | del(.omarchy.clonePaths)' \
    "$src/manifest.json" >"$stage/manifest.json"
  : >"$stage/.omactrl" # The stamp is written only after success.

  [[ -d $dst ]] && mv -T "$dst" "$backup"
  mv -T "$stage" "$dst"
  rebuilt=1
fi

# Register without 'omarchy plugin clone', which adds the bar icon. An icon that
# is on the bar is pointed at the copy; a removed icon stays removed.
register='
  def ours: . == "omarchy.menu" or . == $legacy;
  .plugins = ((.plugins // []) | map(select(.id != $legacy)) | if any(.[]; .id == $id) then . else . + [{id: $id}] end)
  | if (.bar.layout | type) == "object" then
      .bar.layout |= map_values(if type == "array" then map(
        if type == "string" and ours then $id
        elif type == "object" and (.id | ours) then .id = $id
        else . end) else . end)
    else . end
  | .disabledPlugins = ((.disabledPlugins // []) - ["omarchy.menu"] + ["omarchy.menu"])
  | .cloneSourceRestores = ((.cloneSourceRestores // []) - [$id, $legacy] + [$id])'

# Publish atomically. The destination must be in the same state as before it was
# read: a file that was absent is never overwritten, an existing one must match.
target=$(readlink -f "$cfg" 2>/dev/null) || target="$cfg"
state() { if [[ -e $target ]]; then sha256sum <"$target"; else echo absent; fi; }
written=0 done_cfg=0
for _ in 1 2 3 4 5; do
  before=$(state)
  if [[ -s $target ]]; then
    source_cfg="$target"
  else
    source_cfg="${OMARCHY_PATH:-/usr/share/omarchy}/config/omarchy/shell.json"
  fi
  current=$(jq -S -e 'select(.version == 1)' "$source_cfg") || { sleep 0.3; continue; }
  updated=$(jq -S -e --arg id "$id" --arg legacy "$legacy" "$register" <<<"$current") || { sleep 0.3; continue; }
  if [[ $updated == "$current" ]]; then
    # Nothing to write, as long as the file is still the one that was read.
    if [[ $(state) == "$before" ]]; then done_cfg=1; break; fi
    continue
  fi
  mkdir -p "$(dirname "$target")"
  tmpcfg=$(mktemp "$target.XXXXXX")
  [[ -e $target ]] && chmod --reference="$target" "$tmpcfg"
  printf '%s\n' "$updated" >"$tmpcfg"
  if [[ $(state) == "$before" ]]; then
    if [[ $before == absent ]]; then
      # ln fails if the file has appeared, where mv would replace it.
      ln -T "$tmpcfg" "$target" 2>/dev/null && written=1 done_cfg=1
    else
      mv -T "$tmpcfg" "$target"
      written=1 done_cfg=1
    fi
  fi
  rm -f "$tmpcfg"
  ((done_cfg)) && break
  sleep 0.3
done
((done_cfg)) || die "not finished" "shell.json kept changing, so it was left alone. Run: omarchy restart shell"

# Success: record the stamp, then retire the previous copy in one rename.
if ((rebuilt)); then
  printf '%s\n' "$stamp" >"$marker"
  if [[ -d $backup ]]; then
    stage=$(mktemp -d "$plugins/.omactrl.XXXXXX")
    mv -T "$backup" "$stage"
  fi
fi

# The settings no longer name the old copy, so it can go.
if [[ -n $legacy ]]; then
  trash=$(mktemp -d "$plugins/.omactrl.XXXXXX")
  for d in "$legacy_dir" "$legacy_backup"; do
    was_ours "$d" && mv -T "$d" "$trash/${d##*/}"
  done
  rm -rf "$trash"
fi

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
