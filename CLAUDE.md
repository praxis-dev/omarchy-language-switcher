# Language switcher (Omarchy plugin `praxis-dev.language-switcher`)

Public, open source. A `panel` plugin kept loaded, like Omarchy's own OSD
(`/usr/share/omarchy/shell/plugins/osd`), which it copies for the card.
Keep personal details out of code, tests, commits and the preview image.

- `Switcher.qml`: listens for `activelayout`, reads the seat, draws the list
- `Model.js`: rows and the lit row; Qt-free, tested with `node --test`

## Rules

- It only watches; it never switches a layout or binds a key.
- Open the list only when the lit row moved. The input method reader repeats
  itself, and plugging a keyboard in raises `activelayout` too.
- Every `Text` sets `textFormat: Text.PlainText`.
- No open or close animation: one keystroke opens it many times a day.
- Never edit `/usr/share/omarchy`.

## Checks

```bash
node --test tests/ && omarchy plugin validate .
omarchy-input-method cycle && omarchy-shell praxis-dev.language-switcher state
```

`omarchy plugin validate` rejects the symlink in `~/.config/omarchy/plugins`;
run it on this folder. Take `preview.png` on an empty workspace: the card is
slightly see-through and shows what is behind it.
