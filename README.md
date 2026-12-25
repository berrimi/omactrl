# Menu Readline Keys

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
omarchy plugin add https://github.com/berrimi/omarchy-menu-readline-keys.git --enable
```

The shell restarts once while the plugin sets itself up.

## How it works

Omarchy has no supported way to add keys to a menu a plugin doesn't own, so this plugin manages a patched clone for you. When the shell starts, it:

1. Creates a clone of `omarchy.menu` named `<username>.menu`.
2. Copies in the packaged menu files and patches three lines of `Menu.qml`.
3. Restarts the shell, only if something changed.

After a menu update, the new version is copied and patched again. If the patch no longer applies, the clone is removed and you get the stock menu back.

## What it changes

- Creates and overwrites `~/.config/omarchy/plugins/<username>.menu`. Don't edit that folder, your changes will be lost.
- Adds the clone to `plugins` in `~/.config/omarchy/shell.json`, so the menu works with or without its bar icon.
- Restarts `omarchy-shell` when it syncs a change.

If you already have your own `<username>.menu` clone, the plugin leaves it alone and does nothing.

## Requirements

Omarchy 4.6. The patch was checked against the 4.6.0 menu source. It uses `jq`, `flock`, `notify-send` and `ripgrep`.

## Update

```bash
omarchy plugin update outmane.menu-readline-keys
omarchy restart shell
```

## Remove

```bash
omarchy plugin remove outmane.menu-readline-keys
```

This also removes the managed clone and restores the stock menu. Disabling the plugin does the same. If the clone is still there after a few seconds, remove it with `omarchy plugin remove "$USER.menu"`.

## License

MIT
