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

Omarchy has no supported way to add keys to a menu a plugin doesn't own, so OmaCtrl keeps a patched copy of the menu named `<username>.menu-omactrl`.

When the shell starts, it compares a checksum of the packaged menu files and its own script with the last run. If nothing changed, nothing is rebuilt. Otherwise it copies the menu again, patches three lines of `Menu.qml`, and reloads the shell's plugins once. If the patch no longer applies, the copy is removed, the stock menu comes back and a notification says why.

## What it changes

- Creates and replaces `~/.config/omarchy/plugins/<username>.menu-omactrl`. Don't edit that folder.
- Asks the shell to enable the copy, which disables `omarchy.menu`. A menu icon on the bar is swapped for the copy in place. A removed icon stays removed.
- Never writes `shell.json` itself. It only reads it; the shell makes every change.
- Reloads the shell's plugins when it changes something.
- Keeps a lock and a run counter in `~/.local/state/omactrl`.

A folder or active menu copy that OmaCtrl didn't make is left alone.

## Requirements

Omarchy 4.6. The patch and registration were checked against the 4.6.3 source. It uses `jq`, `flock`, `sha256sum` and `notify-send`.

## Update

```bash
omarchy plugin update io.github.berrimi.omactrl
```

## Remove

```bash
omarchy plugin remove io.github.berrimi.omactrl
```

This also removes the menu copy and restores the stock menu. Disabling the plugin does the same. If the copy is still there after a few seconds, run `omarchy plugin disable "$USER.menu-omactrl"` first, then `omarchy plugin remove "$USER.menu-omactrl"`.

If the menu ever fails to open, `omarchy plugin enable omarchy.menu` brings the stock one back.

## License

MIT
