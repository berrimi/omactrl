# OmaCtrl

![preview.png](preview.png)

Ctrl+N, Ctrl+P and Ctrl+M in Omarchy popups.

| Popup | Ctrl+N | Ctrl+P | Ctrl+M |
| --- | --- | --- | --- |
| Menu, clipboard history, bar panels, reminders | Down | Up | Enter |
| App drawer, emoji picker, image picker (grids) | Right | Left | Enter |

Outside these popups your apps receive Ctrl+N, P and M as usual. Arrows and Enter keep working.

## Install

```bash
omarchy plugin add https://github.com/berrimi/omactrl.git --enable
```

## How it works

The plugin loads `omactrl.lua` into Hyprland with `hyprctl eval`. When an Omarchy popup opens, it enables three key binds that send the matching key to the popup, and disables them when the popup closes. It loads again after a restart or a Hyprland config reload. If loading fails, it retries, then notifies you.

It patches nothing, copies nothing, edits no config file and never restarts the shell.

## Requirements

Omarchy 4.6 with Hyprland's Lua config.

## Update

```bash
omarchy plugin update io.github.berrimi.omactrl
```

## Remove

```bash
omarchy plugin remove io.github.berrimi.omactrl
```

Disabling or removing the plugin removes its binds and event handlers from Hyprland at once. Your own Ctrl+N, P and M binds are left alone. If the folder was deleted while the shell was not running, the plugin unloads itself the next time a popup opens.

## License

MIT
