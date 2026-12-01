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

const screen = { width: 1280, height: 800 }
const card = { width: 200, height: 100 }

function slot(extra) {
  return Object.assign({ id: "omarchy.keyboard-layout", x: 1101, y: 0, width: 22, height: 24, visible: true, itemVisible: true }, extra)
}

test("the card hangs under the indicator on a top bar", () => {
  assert.deepStrictEqual(Model.anchor([slot()], screen, { position: "top", size: 26 }, card, 6, 8), { x: 1012, y: 32 })
})

test("it stays on the screen beside an indicator at the edge", () => {
  assert.strictEqual(Model.anchor([slot({ x: 1250 })], screen, { position: "top", size: 26 }, card, 6, 8).x, 1072)
  assert.strictEqual(Model.anchor([slot({ x: 2 })], screen, { position: "top", size: 26 }, card, 6, 8).x, 8)
})

test("it sits above a bottom bar and beside a side bar", () => {
  assert.strictEqual(Model.anchor([slot()], screen, { position: "bottom", size: 26 }, card, 6, 8).y, 668)
  const side = slot({ x: 0, y: 700, width: 28, height: 22 })
  assert.deepStrictEqual(Model.anchor([side], screen, { position: "right", size: 28 }, card, 6, 8), { x: 1046, y: 661 })
  assert.deepStrictEqual(Model.anchor([side], screen, { position: "left", size: 28 }, card, 6, 8), { x: 34, y: 661 })
})

test("no indicator on the bar means no anchor", () => {
  assert.strictEqual(Model.anchor([slot({ id: "omarchy.clock" })], screen, { position: "top" }, card, 6, 8), null)
  assert.strictEqual(Model.anchor([slot({ visible: false })], screen, { position: "top" }, card, 6, 8), null)
  assert.strictEqual(Model.anchor("junk", screen, { position: "top" }, card, 6, 8), null)
})

test("a wider monitor's indicator is not used on a narrower screen", () => {
  const slots = [slot({ x: 2381 }), slot()]
  assert.strictEqual(Model.anchor(slots, screen, { position: "top", size: 26 }, card, 6, 8).x, 1012)
  assert.strictEqual(Model.anchor(slots, { width: 2560, height: 1440 }, { position: "top", size: 26 }, card, 6, 8).x, 2292)
})

test("a cloned indicator counts", () => {
  assert.ok(Model.anchor([slot({ id: "someone.keyboard-layout" })], screen, { position: "top", size: 26 }, card, 6, 8))
})
