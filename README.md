# OmaCtrl

![preview.png](preview.png)

Ctrl+N, Ctrl+P and Ctrl+M in the Omarchy menu, without maintaining a fork yourself.

| Key    | Action        |
| ------ | ------------- |
| Ctrl+N | Next item     |
| Ctrl+P | Previous item |
| Ctrl+M | Select        |

Arrow keys and Enter keep working.

## Install

```bash
omarchy plugin add https://github.com/berrimi/omactrl.git --enable
```

The shell restarts once while the plugin sets itself up.

## How it works

Omarchy has no supported way to add keys to a menu a plugin doesn't own, so this plugin keeps a patched copy of the menu named `<username>.menu-omactrl`.

When the shell starts, it compares a checksum of the packaged menu files and its own script with the last run. If nothing changed, it does nothing. Otherwise it copies the menu again, patches three lines of `Menu.qml` and restarts the shell once. If the patch no longer applies, the copy is removed and a notification says why.

## What it changes

- Creates and replaces `~/.config/omarchy/plugins/<username>.menu-omactrl`. Don't edit that folder.
- In `~/.config/omarchy/shell.json`: registers the copy, disables `omarchy.menu` and, if the menu icon is on the bar, points it at the copy. A removed icon stays removed. The file is replaced atomically, and only if it didn't change while being read.
- Restarts `omarchy-shell` when it changes something.

If you already have your own `<username>.menu-omactrl` clone, the plugin leaves it alone.

## Requirements

Omarchy 4.6. The patch was checked against the 4.6.0 menu source. It uses `jq`, `flock` and `notify-send`.

## Update

```bash
omarchy plugin update io.github.berrimi.omactrl
omarchy restart shell
```

## Remove

```bash
omarchy plugin remove io.github.berrimi.omactrl
```

This also removes the managed clone and restores the stock menu. Disabling the plugin does the same. If the clone is still there after a few seconds, remove it with `omarchy plugin remove "$USER.menu-omactrl"`.

## License

MIT
