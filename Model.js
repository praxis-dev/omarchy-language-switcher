// What the language list shows and which row is lit, kept Qt-free so it runs
// under node (tests/model.test.js).

// xkbcli list prints YAML. Every layout and variant is one block:
//
//   - layout: 'ru'
//     variant: 'phonetic'
//     brief: 'ru'
//     description: Russian (phonetic)
//
// Returns { "ru|phonetic": { brief: "ru", description: "Russian (phonetic)" } }.
// Models and option groups print blocks too, but none of them names a layout.
function layoutTable(text) {
  var table = {}
  var block = null

  function keep() {
    if (block && block.layout !== undefined && block.description) {
      table[block.layout + "|" + (block.variant || "")] = {
        brief: block.brief || "",
        description: block.description
      }
    }
  }

  String(text || "").split("\n").forEach(function (line) {
    var start = /^\s*- /.test(line)
    if (start) {
      keep()
      block = {}
    }
    if (!block) return

    var field = line.match(/^(?:- |  )(layout|variant|brief|description): (.*)$/)
    if (field) block[field[1]] = unquote(field[2])
  })
  keep()

  return table
}

function unquote(value) {
  var text = String(value).trim()
  var quoted = text.match(/^'(.*)'$/) || text.match(/^"(.*)"$/)
  return quoted ? quoted[1] : text
}

// Hyprland lists more than keyboards as keyboards: the virtual one fcitx5
// injects through, the power button, the lid switch. Nobody types on them, so
// a switch they announce is not a switch of language.
var UNTYPED = /^(hl-virtual-keyboard|power-button|sleep-button|lid-switch|video-bus)|(-wmi-hotkeys|-wireless-radio-control)(-\d+)?$/

function isTypedKeyboard(name) {
  return !UNTYPED.test(String(name || ""))
}

// The keyboard the list speaks for: the one the last switch named, else the
// one furthest along its layout list, since only a keyboard in use advances.
function selectKeyboard(keyboards, named) {
  var typed = (keyboards || []).filter(function (keyboard) {
    return keyboard && isTypedKeyboard(keyboard.name)
  })

  return typed.find(function (keyboard) {
    return keyboard.name === named
  }) || typed.reduce(function (furthest, keyboard) {
    return index(keyboard) > index(furthest) ? keyboard : furthest
  }, typed[0]) || null
}

function index(keyboard) {
  return (keyboard && keyboard.active_layout_index) || 0
}

// The activelayout event carries "keyboard,Layout Name". Only the keyboard is
// wanted, and a layout name may hold commas of its own.
function eventKeyboard(data) {
  var name = String(data || "").split(",")[0]
  return isTypedKeyboard(name) ? name : ""
}

// Three letters, upper case: ENG, RUS, DEU. The table's brief is a two-letter
// language code ("en"); Windows shows three, so take them from the layout's
// name when it starts with a word long enough, and fall back to the brief.
function code(description, brief) {
  var word = String(description || "").match(/^[^\s(]+/)
  var text = word && word[0].length >= 3 ? word[0] : (brief || description || "")
  return Array.from(String(text).split("-")[0]).slice(0, 3).join("").toUpperCase()
}

// One row per layout of the keyboard, in the order kb_layout lists them.
function layoutRows(keyboard, table) {
  if (!keyboard || keyboard.layout === undefined) return []

  var layouts = String(keyboard.layout).split(",")
  var variants = String(keyboard.variant || "").split(",")

  return layouts.map(function (layout, position) {
    var variant = variants[position] || ""
    var known = (table || {})[layout + "|" + variant]
    // The active layout's name comes from Hyprland itself, so that row reads
    // right even for a layout the table has never heard of.
    var name = position === index(keyboard) && keyboard.active_keymap
      ? keyboard.active_keymap
      : known ? known.description : layout + (variant ? " (" + variant + ")" : "")

    return { code: code(name, known ? known.brief : layout), name: String(name).slice(0, 60) }
  })
}

var ENGINE_CODES = { mozc: "あ", hangul: "한", pinyin: "拼", chewing: "注", cangjie5: "倉" }

// Input methods that compose text (Japanese, Chinese, Korean) come after the
// layouts, as Super + I steps through them. The methods named keyboard-* are
// the layouts themselves and are already listed.
function engineRows(state) {
  var methods = state && Array.isArray(state.methods) ? state.methods : []

  return methods.filter(isEngine).slice(0, 20).map(function (method) {
    var current = method === state.current
    var name = current && state.name ? state.name : method
    var label = current && state.label ? state.label : ENGINE_CODES[method]

    return {
      code: label ? Array.from(String(label)).slice(0, 3).join("") : code(method, ""),
      name: String(name).slice(0, 60)
    }
  })
}

function isEngine(method) {
  return typeof method === "string" && method !== "" && method.indexOf("keyboard-") !== 0
}

function rows(keyboard, table, state) {
  return layoutRows(keyboard, table).concat(engineRows(state))
}

// The lit row: the engine in use when there is one, else the active layout.
function selected(keyboard, state) {
  var layouts = keyboard && keyboard.layout !== undefined ? String(keyboard.layout).split(",").length : 0
  var methods = state && Array.isArray(state.methods) ? state.methods.filter(isEngine) : []
  var engine = state ? methods.indexOf(state.current) : -1

  if (engine !== -1) return layouts + engine
  return layouts ? Math.min(index(keyboard), layouts - 1) : -1
}

// Where the card goes so that it hangs off the bar's language indicator, as a
// top-left corner on the screen, or null when the indicator is not on the bar
// (the caller then falls back to the bottom of the screen).
//
// `slots` is what `omarchy-shell shell debugBarGeometry` reports: one entry per
// widget per monitor, in the coordinates of that monitor's bar. Entries do not
// say which monitor they are from, so on a screen narrower than another the
// ones that would fall off it are dropped, and the rightmost of the rest is
// taken: a widget in the right section sits furthest right on its own screen.
var INDICATOR = "omarchy.keyboard-layout"

function anchor(slots, screen, bar, card, gap, margin) {
  if (!Array.isArray(slots) || !screen || !card) return null
  var position = bar && bar.position ? String(bar.position) : "top"
  var size = bar && bar.size > 0 ? bar.size : 0
  var vertical = position === "left" || position === "right"

  var slot = slots.filter(function (entry) {
    return entry && (entry.id === INDICATOR || /\.keyboard-layout$/.test(String(entry.id)))
      && entry.visible === true && entry.itemVisible !== false
      && entry.x >= 0 && entry.y >= 0
      && (vertical ? entry.y + entry.height <= screen.height : entry.x + entry.width <= screen.width)
  }).reduce(function (best, entry) {
    if (!best) return entry
    return (vertical ? entry.y > best.y : entry.x > best.x) ? entry : best
  }, null)
  if (!slot) return null

  function clamp(value, room) {
    return Math.round(Math.max(margin, Math.min(value, room - margin)))
  }

  if (vertical) {
    var thickness = size || slot.x + slot.width
    return {
      x: position === "left" ? thickness + gap : screen.width - thickness - gap - card.width,
      y: clamp(slot.y + slot.height / 2 - card.height / 2, screen.height - card.height)
    }
  }

  var depth = size || slot.y + slot.height
  return {
    x: clamp(slot.x + slot.width / 2 - card.width / 2, screen.width - card.width),
    y: position === "bottom" ? screen.height - depth - gap - card.height : depth + gap
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    anchor: anchor,
    code: code,
    engineRows: engineRows,
    eventKeyboard: eventKeyboard,
    isTypedKeyboard: isTypedKeyboard,
    layoutRows: layoutRows,
    layoutTable: layoutTable,
    rows: rows,
    selectKeyboard: selectKeyboard,
    selected: selected
  }
}
