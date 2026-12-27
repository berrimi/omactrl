#!/bin/bash
# OmaCtrl: keeps a patched copy of omarchy.menu registered.
#
# This script never writes shell.json. Enabling and disabling go through the
# shell, which is the only writer. The config is read, nothing more.
#
#   sync.sh              build, patch and register the copy if needed
#   sync.sh cleanup DIR  remove the copy once the plugin in DIR is gone or off
# Cleanup is run by Service.qml from a copy of this text held in memory, so no
# file outside the plugin's own folder is ever executed.
set -euo pipefail

self="io.github.berrimi.omactrl"
mode="${1:-sync}"
plugin_dir="${2:-}"
user="${USER:-$(id -un)}"
omarchy="${OMARCHY_PATH:-/usr/share/omarchy}"
src="$omarchy/shell/plugins/menu"
plugins="$HOME/.config/omarchy/plugins"
cfg="$HOME/.config/omarchy/shell.json"
id="$user.menu-omactrl"
dst="$plugins/$id"
marker="$dst/.omactrl"
backup="$plugins/.omactrl-backup"

notify() { notify-send "OmaCtrl: $1" "$2" 9>&- || true; }
die() { notify "$1" "$2"; exit 1; }

for tool in jq flock sha256sum omarchy-shell; do
  command -v "$tool" >/dev/null || die "not started" "Missing command: $tool"
done

[[ $user =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || die "not started" "Unsupported user name: $user"

# Lock and counter live in a private folder, never in a shared one like /tmp.
state="$HOME/.local/state/omactrl"
(umask 077 && mkdir -p "$state") || die "not started" "Cannot create $state"
[[ -d $state && ! -L $state && -O $state ]] || die "not started" "$state is not a folder you own"
chmod 700 "$state"
[[ ! -L $state/lock ]] || die "not started" "$state/lock is a link"

# Cleanup waits for a removal to finish before it takes the lock.
[[ $mode != cleanup ]] || sleep 3

# One run at a time. Children get 9>&- so none of them keeps the lock.
exec 9>>"$state/lock"
flock -w 60 9 || exit 0

# ---- files ----------------------------------------------------------------
exists() { [[ -e $1 || -L $1 ]]; }
# Ours: a real directory holding our marker. Nothing else is moved or deleted.
owned() { [[ -d $1 && ! -L $1 && -O $1 && -f $1/.omactrl && ! -L $1/.omactrl ]]; }

# Settle a leftover backup. Returns 1, changing nothing, if either path is
# not what an interrupted run would have left.
restore() {
  exists "$backup" || return 0
  owned "$backup" || return 1
  if exists "$dst"; then
    owned "$dst" || return 1
    if [[ -s $marker ]]; then rm -rf "$backup"; return 0; fi
    rm -rf "$dst"
  fi
  mv -T "$backup" "$dst"
}

# ---- shell ----------------------------------------------------------------
ipc() { omarchy-shell shell "$@" 2>/dev/null 9>&-; }
wait_for() {
  local _
  for _ in {1..100}; do
    "$@" && return 0
    sleep 0.2
  done
  return 1
}
listed() { ipc listPlugins | jq -e --arg id "$1" "any(.[]; .id == \$id and (${2:-true}))" >/dev/null 2>&1; }
config() {
  local file="$cfg"
  [[ -s $file ]] || file="$omarchy/config/omarchy/shell.json"
  jq -e "$@" "$file" >/dev/null 2>&1
}
recorded() { config --arg id "$1" 'any(.plugins[]?; .id == $id)'; }
on_bar() { config --arg id "$1" 'any(.bar.layout // {} | .[]? | .[]?; (if type == "object" then .id else . end) == $id)'; }
referenced() { recorded "$1" || on_bar "$1"; }
unreferenced() { ! referenced "$1"; }
set_enabled() { [[ $(ipc setPluginEnabled "$1" "$2") == ok ]]; }

# Disable a copy so the shell restores the stock menu, then delete it.
# 'omarchy plugin remove' is not used: it skips the disable when a menu has no
# bar icon, which would leave the stock menu switched off.
drop() {
  local copy="$1" dir="$2"
  # With unreadable settings there is no telling whether the copy is in use.
  config '.version == 1' || return 1
  if referenced "$copy"; then
    ipc rescanPlugins >/dev/null || return 1
    wait_for listed "$copy" || return 1
    set_enabled "$copy" false || return 1
    wait_for unreferenced "$copy" || return 1
  fi
  rm -rf "$dir"
  ipc rescanPlugins >/dev/null || true
}

# ---- cleanup --------------------------------------------------------------
if [[ $mode == cleanup ]]; then
  if ! exists "$dst" && owned "$backup"; then mv -T "$backup" "$dst"; fi
  owned "$dst" || exit 0
  # No answer, or a scan still running, means unknown: keep the copy.
  listed omarchy.menu || exit 0
  if [[ -d $plugin_dir ]]; then
    listed "$self" '.enabled == false' || exit 0
  fi
  drop "$id" "$dst" || notify "cleanup unfinished" "Run: omarchy plugin disable $id"
  exit 0
fi

# ---- sync -----------------------------------------------------------------
stage=""
trap 'restore || true; [[ -z $stage ]] || rm -rf "$stage"' EXIT

wait_for listed "$self" || exit 0
listed "$self" '.enabled' || exit 0
[[ -f $src/Menu.qml && -f $src/manifest.json ]] || die "not started" "Omarchy's menu was not found in $src"
config '.version == 1' || die "nothing changed" "$cfg is not valid. Fix it, then run: omarchy restart shell"

restore || die "recovery stopped" "$dst or $backup is not a copy this plugin made. Both were left alone. Move yours elsewhere, then run: omarchy restart shell"

# Versions before 0.3 named their copy <username>.menu.
was_ours() { [[ -d $1 && ! -L $1 && -O $1 && -f $1/.readline-keys && ! -L $1/.readline-keys ]]; }
legacy_id="$user.menu"
legacy_dir="$plugins/$legacy_id"
legacy_backup="$plugins/.readline-backup"
legacy=""
if was_ours "$legacy_dir" || { ! exists "$legacy_dir" && was_ours "$legacy_backup"; }; then
  legacy="$legacy_id"
fi

# Another active copy of the menu would conflict with this one.
for m in "$plugins"/*/manifest.json; do
  [[ -f $m ]] || continue
  other=$(jq -r 'select(.omarchy.clonedFrom == "omarchy.menu") | .id' "$m" 2>/dev/null) || continue
  [[ -n $other && $other != "$id" && $other != "$legacy" ]] || continue
  if referenced "$other"; then
    die "not installed" "Another copy of the menu is active: $other. Disable it with: omarchy plugin disable $other"
  fi
done

if exists "$dst" && ! owned "$dst"; then
  die "not installed" "$dst was not made by this plugin. Move it elsewhere, then run: omarchy restart shell"
fi

# Staging folders left by a run that was killed.
for d in "$plugins"/.omactrl.??????; do
  if owned "$d"; then rm -rf "$d"; fi
done

# Changes only when Omarchy's menu files or this script change.
stamp=$({ (cd "$src" && find . -type f -print0 | sort -z | xargs -0 sha256sum); sha256sum <"$0"; } | sha256sum)
old=""
[[ -f $marker ]] && old=$(<"$marker")

# The manifest 'omarchy plugin clone' would make.
full_manifest() {
  jq --arg id "$id" '.id = $id | .name = "Menu (patched by OmaCtrl)"
    | .description = "Omarchy menu with Ctrl+N/P/M. Managed by OmaCtrl: don\u0027t edit, remove OmaCtrl to get the stock menu."
    | if (.barWidget | type) == "object" then .barWidget.displayName = .name else . end
    | .omarchy = ((.omarchy // {}) + {clonedFrom: "omarchy.menu"}) | del(.omarchy.clonePaths)' \
    "$src/manifest.json"
}

# Replace the copy's manifest in one rename, so it is never left half written.
put_manifest() {
  local tmp
  tmp=$(mktemp "$dst/.manifest.XXXXXX") && cat >"$tmp" && chmod 644 "$tmp" &&
    mv -T "$tmp" "$dst/manifest.json"
}

# The shell watches the plugins folder: any write in the copy reloads plugins,
# which runs this script again. So a run with nothing to do must write nothing.
if [[ $stamp == "$old" && -z $legacy ]] && recorded "$id" && ! on_bar omarchy.menu &&
  cmp -s <(full_manifest) "$dst/manifest.json"; then
  exit 0
fi

# Hard stop against any other loop: at most 5 runs that change things in 2 minutes.
runs="$state/runs"
now=$(date +%s)
recent=()
if [[ -f $runs && ! -L $runs ]]; then
  while read -r t; do
    # Only plain numbers: bash arithmetic would execute anything else.
    [[ $t =~ ^[0-9]{1,12}$ ]] || continue
    if ((10#$t <= now && now - 10#$t < 120)); then recent+=("$t"); fi
  done <"$runs"
fi
if ((${#recent[@]} >= 5)); then
  die "stopped" "Setup ran 5 times in 2 minutes without settling. Wait 2 minutes, then run: omarchy restart shell"
fi
tmp=$(mktemp "$state/runs.XXXXXX")
printf '%s\n' "${recent[@]}" "$now" >"$tmp"
mv -T "$tmp" "$runs"

changed=0
if [[ $stamp != "$old" ]]; then
  mkdir -p "$plugins"
  stage=$(mktemp -d "$plugins/.omactrl.XXXXXX")
  : >"$stage/.omactrl" # The stamp is written only after success.
  cp -aL "$src/." "$stage/"

  sed -i -E \
    -e 's/(event\.key === Qt\.Key_Up)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_P)) {/' \
    -e 's/(event\.key === Qt\.Key_Down)\) \{/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_N)) {/' \
    -e 's/(event\.key === Qt\.Key_Enter) \|\|/\1 || (event.modifiers === Qt.ControlModifier \&\& event.key === Qt.Key_M) ||/' \
    "$stage/Menu.qml"

  # Each key must have landed exactly once, or go back to the stock menu.
  for key in P N M; do
    if [[ $(grep -c "event.key === Qt.Key_$key)" "$stage/Menu.qml") != 1 ]]; then
      if owned "$dst"; then drop "$id" "$dst" || true; fi
      if [[ -n $legacy ]] && was_ours "$legacy_dir"; then drop "$legacy" "$legacy_dir" || true; fi
      die "Ctrl+N/P/M are off" "Omarchy changed how the menu handles keys, so the patch did not apply. You need an update of this plugin."
    fi
  done

  full_manifest >"$stage/manifest.json"

  if [[ -d $dst ]]; then mv -T "$dst" "$backup"; fi
  mv -T "$stage" "$dst"
  stage=""
  changed=1
fi

failed() { die "not finished" "The shell did not register the menu. Check $cfg, then run: omarchy restart shell"; }

# Retire a copy from an older version. The shell puts the stock menu back first.
if [[ -n $legacy ]]; then
  if ! exists "$legacy_dir"; then mv -T "$legacy_backup" "$legacy_dir"; fi
  drop "$legacy" "$legacy_dir" || failed
  if was_ours "$legacy_backup"; then rm -rf "$legacy_backup"; fi
  changed=1
fi

if ! jq -e . "$dst/manifest.json" >/dev/null 2>&1; then full_manifest | put_manifest; fi
ipc rescanPlugins >/dev/null || failed
wait_for listed "$id" || failed

# A plugins[] record keeps the copy on even with no bar icon. A bar widget only
# gets an icon when enabled, so the record is made while it is just a menu.
if ! recorded "$id"; then
  if on_bar "$id"; then
    set_enabled "$id" false || failed
    wait_for unreferenced "$id" || failed
  fi
  full_manifest | jq '.kinds = ["menu"] | del(.barWidget, .entryPoints.barWidget)' | put_manifest
  ipc rescanPlugins >/dev/null || failed
  wait_for listed "$id" '.kinds == ["menu"]' || failed
  set_enabled "$id" true || failed
  wait_for recorded "$id" || failed
  changed=1
fi
if ! cmp -s <(full_manifest) "$dst/manifest.json"; then
  full_manifest | put_manifest
fi
ipc rescanPlugins >/dev/null || failed
wait_for listed "$id" '.kinds | index("bar-widget")' || failed

# Stock icon on the bar: the shell swaps it for the copy, in the same place.
# No icon on the bar: it stays that way.
if on_bar omarchy.menu; then
  set_enabled "$id" true || failed
  wait_for on_bar "$id" || failed
  changed=1
fi

# Success: record the stamp, then retire the previous copy in one rename.
if [[ $stamp != "$old" ]]; then printf '%s\n' "$stamp" >"$marker"; fi
if [[ -d $backup ]]; then
  stage=$(mktemp -d "$plugins/.omactrl.XXXXXX")
  : >"$stage/.omactrl"
  mv -T "$backup" "$stage/old"
fi

((changed)) || exit 0

# The same call 'omarchy plugin update' makes to load new plugin code.
ipc reloadPlugins >/dev/null || die "restart needed" "Run: omarchy restart shell"
wait_for listed "$self" || true
sleep 1
if [[ -z $old ]]; then
  notify "Ctrl+N/P/M are ready" "Open the menu to use them."
elif [[ $stamp != "$old" ]]; then
  notify "menu re-patched" "Omarchy's menu or this plugin changed. Ctrl+N/P/M were applied to the new version."
fi
