const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

const XKB = `
models:
- name: 'pc105'
  vendor: 'Generic'
  description: Generic 105-key PC
layouts:
- layout: 'us'
  variant: ''
  brief: 'en'
  description: English (US)
  iso639: ['eng']
- layout: 'ru'
  variant: ''
  brief: 'ru'
  description: Russian
- layout: 'ru'
  variant: 'phonetic'
  brief: 'ru'
  description: Russian (phonetic)
- layout: 'de'
  variant: ''
  brief: 'de'
  description: German
option_groups:
- name: 'grp'
  description: Switching to another layout
`

const table = Model.layoutTable(XKB)

function keyboard(extra) {
  return Object.assign({
    name: "at-translated-set-2-keyboard",
    layout: "us,ru",
    variant: ",",
    active_keymap: "English (US)",
    active_layout_index: 0
  }, extra)
}

test("the table is keyed by layout and variant", () => {
  assert.deepStrictEqual(table["ru|phonetic"], { brief: "ru", description: "Russian (phonetic)" })
  assert.deepStrictEqual(table["us|"], { brief: "en", description: "English (US)" })
  assert.strictEqual(Object.keys(table).length, 4)
})

test("one row per layout, in kb_layout order", () => {
  assert.deepStrictEqual(Model.rows(keyboard(), table, {}), [
    { code: "ENG", name: "English (US)" },
    { code: "RUS", name: "Russian" }
  ])
})

test("a variant picks its own description", () => {
  const rows = Model.rows(keyboard({ layout: "us,ru,de", variant: ",phonetic," }), table, {})
  assert.deepStrictEqual(rows.map(row => row.name), ["English (US)", "Russian (phonetic)", "German"])
  assert.deepStrictEqual(rows.map(row => row.code), ["ENG", "RUS", "GER"])
})

test("a layout missing from the table still gets a row", () => {
  const rows = Model.rows(keyboard({ layout: "us,zz", variant: ",odd" }), table, {})
  assert.deepStrictEqual(rows[1], { code: "ZZ", name: "zz (odd)" })
})

test("the active row takes Hyprland's own name", () => {
  const rows = Model.rows(keyboard({ layout: "zz,us", active_keymap: "Custom thing" }), {}, {})
  assert.deepStrictEqual(rows[0], { code: "CUS", name: "Custom thing" })
})

test("the lit row follows the active layout", () => {
  assert.strictEqual(Model.selected(keyboard(), {}), 0)
  assert.strictEqual(Model.selected(keyboard({ active_layout_index: 1 }), {}), 1)
  assert.strictEqual(Model.selected(null, {}), -1)
})

test("composing input methods follow the layouts", () => {
  const state = { methods: ["keyboard-us", "mozc", "pinyin"], current: "mozc", name: "Mozc", label: "あ" }
  assert.deepStrictEqual(Model.rows(keyboard(), table, state).slice(2), [
    { code: "あ", name: "Mozc" },
    { code: "拼", name: "pinyin" }
  ])
  assert.strictEqual(Model.selected(keyboard(), state), 2)
  assert.strictEqual(Model.selected(keyboard(), Object.assign({}, state, { current: "keyboard-us" })), 0)
})

test("buttons and virtual keyboards are not typed on", () => {
  assert.strictEqual(Model.isTypedKeyboard("hl-virtual-keyboard-fcitx5"), false)
  assert.strictEqual(Model.isTypedKeyboard("power-button-1"), false)
  assert.strictEqual(Model.isTypedKeyboard("dell-wmi-hotkeys"), false)
  assert.strictEqual(Model.isTypedKeyboard("keychron-k2"), true)
})

test("the keyboard named by the switch wins, else the furthest along", () => {
  const seat = [
    keyboard({ name: "power-button", active_layout_index: 1 }),
    keyboard({ name: "a" }),
    keyboard({ name: "b", active_layout_index: 1 })
  ]
  assert.strictEqual(Model.selectKeyboard(seat, "a").name, "a")
  assert.strictEqual(Model.selectKeyboard(seat, "").name, "b")
  assert.strictEqual(Model.selectKeyboard(seat, "unplugged").name, "b")
  assert.strictEqual(Model.selectKeyboard([seat[0]], ""), null)
})

test("the event names its keyboard ahead of a layout that may hold commas", () => {
  assert.strictEqual(Model.eventKeyboard("keychron-k2,English (US, intl.)"), "keychron-k2")
  assert.strictEqual(Model.eventKeyboard("hl-virtual-keyboard-fcitx5,English (US)"), "")
})

test("markup in a name stays text and long names are cut", () => {
  const rows = Model.rows(keyboard({ active_keymap: "<img src=x>" + "a".repeat(200) }), table, {})
  assert.strictEqual(rows[0].name.length, 60)
  assert.strictEqual(rows[0].code, "<IM")
})
