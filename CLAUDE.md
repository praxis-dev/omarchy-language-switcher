# Language switcher (Omarchy plugin `praxis-dev.language-switcher`)

Public, open source. A `panel` plugin kept loaded, like Omarchy's own OSD
(`/usr/share/omarchy/shell/plugins/osd`). The card is sized as the shell's
dropdown list is (`Ui/Dropdown.qml`): `Style.font.body`, `popupRowHeight`,
`controlPaddingX`. Use those tokens, never sizes of its own.
Keep personal details out of code, tests, commits and the preview image.

- `Switcher.qml`: listens for `activelayout`, reads the seat, draws the list
- `Model.js`: rows, the lit row and where the card goes (`anchor`); Qt-free,
  tested with `node --test`
- `watch.lua`: runs inside Hyprland, loaded by the plugin with `hyprctl eval`
  at start and after every config reload. Tracks which keys are down, answers
  `held` / `lifted` / `idle` to `hyprctl repl`, calls the plugin's `lifted`
  when the first held key goes up, and sets the no-fade layer rule

The list stays while the keys of the shortcut are held and closes on the
first key lifted (Igor, 2026-12-01: "the moment the first thumb is lifted",
no fades, no lag). A switch whose keys are already up opens nothing; a switch
no key made (a click on the bar) closes by the 1.4 s timer.

The card hangs off the bar's `omarchy.keyboard-layout` widget. A third-party
plugin gets no API for another widget's place, so the place is read from
`omarchy-shell shell debugBarGeometry` (a debug report that may change; with
nothing usable the card falls back to the bottom centre). Its entries do not
name their monitor, so two monitors of different widths are told apart by
what fits on the screen; that case is covered by tests only.

## Rules

- It only watches; it never switches a layout, binds a key or edits a config
  file. `watch.lua` is a listener, gone on the next config reload.
- Open the list only when the lit row moved. The input method reader repeats
  itself, and plugging a keyboard in raises `activelayout` too.
- Every `Text` sets `textFormat: Text.PlainText`.
- The border is the theme's popup border at one pixel, never the theme's
  width: Igor found the full-width border heavy on a card this small.
- No open or close animation, in QML or from Hyprland (the layer rule in
  `watch.lua`): one keystroke opens it many times a day.
- Never edit `/usr/share/omarchy`.

## Checks

```bash
node --test tests/ && omarchy plugin validate .
omarchy-input-method cycle && omarchy-shell praxis-dev.language-switcher state
(wtype -P F24 -s 700 -p F24 &); sleep 0.15; omarchy-input-method cycle   # held
```

The running shell keeps the old QML until `omarchy-restart-shell`.

`omarchy plugin validate` rejects the symlink in `~/.config/omarchy/plugins`;
run it on this folder. Take `preview.png` on an empty workspace: the card is
slightly see-through and shows what is behind it.
