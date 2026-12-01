# Language switcher for Omarchy

Shows the list of your keyboard languages each time you switch, with the new
one lit, the way Windows does on Win + Space. It follows the
[Omarchy](https://omarchy.org/) theme: colors, border color, corners, font and row
size are the ones the shell's own popups use, and they change with the theme. The list
hangs off the language indicator on the bar, wherever you keep it.

![The list under the bar's language indicator: ENG English (US), RUS Russian, with Russian lit](preview.png)

Omarchy by itself changes two letters on the bar when you switch. With three
languages, or with your eyes on the text, you find out which one you landed on
by typing in it. The list tells you before you type.

- Opens on every switch, however it was made: Super + I, a click on the bar,
  or an xkb option such as Alt + Shift
- Lists every layout in `kb_layout`, in order, by name; variants keep theirs
  ("Russian (phonetic)")
- Lists fcitx5 input methods (Japanese, Chinese, Korean) after the layouts,
  as Super + I steps through them
- Opens beside the bar's language indicator, on a top, bottom, left or right
  bar; with no indicator on the bar, or the bar hidden, at the bottom of the
  screen where the volume popup sits
- Stays while you hold the keys of the shortcut and is gone the moment you
  lift the first of them, with no fade; a quick tap switches without it
- After a switch made without keys (a click on the bar) it closes by itself
  in 1.4 seconds
- Never takes focus and lets clicks through
- Stays away when there is one language, and when a keyboard is merely plugged in

It only watches. It does not switch layouts, bind keys or edit any config file.

## Install

```bash
omarchy plugin add https://github.com/praxis-dev/omarchy-language-switcher --enable
```

You need two or more layouts to see anything. In `~/.config/hypr/input.lua`:

```lua
hl.config({
  input = {
    kb_layout = "us,ru",
  },
})
```

Then hold Super and press I.

## Requirements

Omarchy 4 with its shell (Quickshell) on Hyprland. It uses only what Omarchy
already ships: `hyprctl`, `xkbcli` (libxkbcommon) and `omarchy-shell`. There
is nothing else to install.

## Remove

```bash
omarchy plugin remove praxis-dev.language-switcher
```

That disables the plugin and deletes its folder; nothing else on the system is
changed.

## Commands

```bash
omarchy-shell praxis-dev.language-switcher show    # open the list now
omarchy-shell praxis-dev.language-switcher hold    # open it and keep it open
omarchy-shell praxis-dev.language-switcher close
omarchy-shell praxis-dev.language-switcher state   # rows and the lit one, as JSON
```

## How it works

Hyprland raises an `activelayout` event on every switch. The plugin then reads
`hyprctl -j devices` for the keyboard that switched and names its layouts from
`xkbcli list`. Devices Hyprland calls keyboards but nobody types on (the power
button, the fcitx5 virtual keyboard) are ignored. The indicator's place on the
bar comes from `omarchy-shell shell debugBarGeometry`. Nothing is read from
the network.

To know when a key is lifted, the plugin loads `watch.lua` into Hyprland's Lua
with `hyprctl eval` when it starts and after each config reload. That file
listens to key events, keeps no record of what was typed beyond which keys
are down, and adds one layer rule that turns off Hyprland's fade for the
list. A config reload removes it. On a Hyprland without Lua the list still
opens and closes by itself after 1.4 seconds.

## Develop

```bash
node --test tests/ && omarchy plugin validate .
```

## License

MIT. The detection of real keyboards follows Omarchy's own layout widget.
