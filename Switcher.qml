import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The list of keyboard languages, shown each time the language changes, with
// the new one lit. It only watches: whatever switched the layout (Super + I,
// the bar, an xkb option like Alt + Shift) raises the same Hyprland event, and
// that event is what opens the list. It stays while the keys of the shortcut
// are held and goes the moment the first of them is lifted.
Item {
  id: root

  property bool opened: false
  property var rows: []
  property int selected: -1
  // How long the list stays after a switch no key was held for (a click on
  // the bar), and after any switch when Hyprland cannot be asked about keys.
  property int duration: 1400
  // A held list whose "lifted" never arrives must not stay for good.
  property int holdLimit: 30000
  // Set when a key was lifted while Hyprland was still being asked whether the
  // shortcut is held: the answer "held" is then already out of date.
  property bool lifted: false

  // Every layout xkb knows, read once: it turns "ru" into "Russian".
  property var table: ({})
  property var keyboards: []
  // Where every bar widget sits, as the shell reports it, to find the language
  // indicator the list hangs off. Empty until read, and when the bar is gone.
  property var barSlots: []
  // The host hands a plugin its view of the shell, which says where the bar is.
  property var shell: null
  // The keyboard the last switch named, which is the one being typed on.
  property string typedKeyboard: ""
  readonly property var inputState: Commons.InputMethodState.state

  // A switch announced while a reading is in flight would be answered with
  // the layout it replaced, so that reading is thrown away and taken again.
  property bool stale: false
  // Whether the reading under way was asked for by a switch, as opposed to a
  // config reload or the first reading at login, which open nothing.
  property bool announce: false

  // Sized as the shell's own dropdown lists are: its row height, its text
  // size and its paddings, so the list reads as part of the bar's popups.
  readonly property int pad: Style.spacing.xs
  readonly property int rowPadX: Style.spacing.controlPaddingX
  readonly property int rowGap: Style.spacing.labelGap
  readonly property int gap: Style.spacing.controlGap
  readonly property int rowHeight: Style.spacing.popupRowHeight
  readonly property int maxNameWidth: Style.space(240)

  // Columns are as wide as their widest entry, so the codes line up and the
  // card fits its text whatever the layouts are called.
  readonly property int codeWidth: {
    var widest = 0
    for (var i = 0; i < rows.length; i++) widest = Math.max(widest, codeMetrics.advanceWidth(rows[i].code))
    return Math.ceil(widest)
  }
  readonly property int nameWidth: {
    var widest = 0
    for (var i = 0; i < rows.length; i++) widest = Math.max(widest, nameMetrics.advanceWidth(rows[i].name))
    return Math.min(Math.ceil(widest), root.maxNameWidth)
  }
  readonly property int rowWidth: root.rowPadX + root.codeWidth + root.gap + root.nameWidth + root.rowPadX

  function read(announced) {
    if (announced) announce = true
    if (devices.running) stale = true
    else devices.running = true
    // The indicator comes and goes with the second layout, and moves when the
    // bar is rearranged, so its place is read again with every reading.
    if (!slots.running) slots.running = true
  }

  // Works out the rows and the lit one, and opens the list when a switch moved
  // it. A reading that changed nothing opens nothing: plugging a keyboard in
  // raises the same event as switching a language, and the input method
  // reader repeats itself.
  function apply(announced) {
    var keyboard = Model.selectKeyboard(keyboards, typedKeyboard)
    var nextRows = Model.rows(keyboard, table, inputState)
    var nextSelected = Model.selected(keyboard, inputState)
    var moved = nextSelected !== selected

    rows = nextRows
    selected = nextSelected

    if (announced && moved && nextSelected >= 0) ask()
  }

  // Asks Hyprland (watch.lua) whether the keys that made the switch are still
  // down, and opens the list as the answer says.
  function ask() {
    if (rows.length < 2) return
    lifted = false
    held.running = true
  }

  function answer(text) {
    var state = String(text || "").trim()

    if (state === "held") {
      if (lifted) return
      opened = true
      hideTimer.interval = holdLimit
      hideTimer.restart()
    } else if (state === "lifted") {
      opened = false
      hideTimer.stop()
    } else {
      // "idle", or no answer at all: an older Hyprland, or watch.lua not loaded.
      show()
    }
  }

  function show() {
    if (rows.length < 2) return
    opened = true
    hideTimer.interval = duration
    hideTimer.restart()
  }

  function close() {
    opened = false
    hideTimer.stop()
  }

  Component.onCompleted: {
    names.running = true
    watcher.running = true
    read(false)
  }

  // Japanese, Chinese and Korean engines switch inside fcitx5 and raise no
  // Hyprland event; the shell's own reader reports them.
  onInputStateChanged: apply(true)

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || !event.name) return
      var name = String(event.name)

      if (name === "activelayout") {
        var keyboard = Model.eventKeyboard(event.data)
        if (!keyboard) return
        root.typedKeyboard = keyboard
        root.read(true)
      } else if (name === "configreloaded") {
        // kb_layout may have gained or lost a layout, and the reload threw
        // away what the plugin had loaded into Hyprland's Lua.
        root.read(false)
        watcher.running = true
      }
    }
  }

  Process {
    id: devices
    command: ["hyprctl", "-j", "devices"]
    onRunningChanged: running ? stall.restart() : stall.stop()
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.stale) {
          root.stale = false
          Qt.callLater(function() { devices.running = true })
          return
        }

        var announced = root.announce
        root.announce = false

        var listed
        try {
          listed = JSON.parse(text || "{}").keyboards
        } catch (e) {
          return
        }
        if (!Array.isArray(listed)) return

        root.keyboards = listed
        root.apply(announced)
      }
    }
  }

  // A hyprctl that never returns would block every later reading.
  Timer {
    id: stall
    interval: 5000
    onTriggered: devices.running = false
  }

  // The shell has no plugin API for another widget's place on the bar; this
  // is its own debug report, asked for over its socket. If it ever goes away
  // the list falls back to the bottom of the screen.
  Process {
    id: slots
    command: ["omarchy-shell", "shell", "debugBarGeometry"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var listed = JSON.parse(text || "[]")
          if (Array.isArray(listed)) root.barSlots = listed
        } catch (e) {
        }
      }
    }
  }

  // Loads watch.lua into Hyprland: the key listener, and the rule that keeps
  // Hyprland from fading the list in and out. JSON quoting is Lua quoting too
  // for any path a plugin folder can have.
  Process {
    id: watcher
    command: ["hyprctl", "eval", "dofile(" + JSON.stringify(
      decodeURIComponent(String(Qt.resolvedUrl("watch.lua")).replace(/^file:\/\//, ""))) + ")"]
  }

  Process {
    id: held
    command: ["hyprctl", "repl", "return language_switcher and language_switcher.watch() or 'none'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.answer(text)
    }
  }

  Process {
    id: names
    command: ["xkbcli", "list", "--load-exotic"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.table = Model.layoutTable(text)
        root.apply(false)
      }
    }
  }

  Timer {
    id: hideTimer
    interval: root.duration
    onTriggered: root.opened = false
  }

  FontMetrics {
    id: codeMetrics
    font.family: Style.font.family
    font.bold: true
    font.pixelSize: Style.font.body
  }

  FontMetrics {
    id: nameMetrics
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  ShellIpc {
    target: "praxis-dev.language-switcher"
    function show(): string { root.show(); return root.opened ? "ok" : "one language" }
    function hold(): string { root.show(); hideTimer.stop(); return root.opened ? "ok" : "one language" }
    function close(): string { root.close(); return "ok" }
    // Called by watch.lua when the first key of the shortcut is lifted.
    function lifted(): string { root.lifted = true; root.close(); return "ok" }
    function state(): string {
      return JSON.stringify({ opened: root.opened, selected: root.selected, rows: root.rows })
    }
    function ping(): string { return "ok" }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "omarchy-language-switcher"
    // Something to look at, never to click: the input region stays empty so
    // the list cannot get between the pointer and the window under it.
    mask: Region {}

    BorderSurface {
      id: card
      width: card.borderLeft + root.pad + root.rowWidth + root.pad + card.borderRight
      height: card.borderTop + root.pad + root.rowHeight * root.rows.length
        + root.rowGap * Math.max(0, root.rows.length - 1) + root.pad + card.borderBottom
      // Hung off the bar's language indicator. Without one (a bar with the
      // indicator removed, a hidden bar) it sits where Omarchy's volume popup
      // does, at the bottom of the screen.
      readonly property var barState: root.shell && root.shell.bar ? root.shell.bar : null
      readonly property var spot: barState && barState.barHidden === true ? null : Model.anchor(
        root.barSlots,
        { width: panel.width, height: panel.height },
        {
          position: barState ? barState.position : "top",
          size: barState && panel.screen && barState.barSizeFor ? barState.barSizeFor(panel.screen.name) : 0
        },
        { width: card.width, height: card.height },
        Math.max(Style.gapsOut, Style.space(4)),
        Math.max(Style.gapsOut, Style.space(4)))
      x: spot ? spot.x : Math.round((parent.width - width) / 2)
      y: spot ? spot.y : parent.height - height - Style.space(67)
      color: Commons.Color.popups.background
      // The theme's popup border (the Hyprland window border's colors), drawn
      // one pixel wide whatever width the theme gives its larger popups.
      borderSpec: Border.withWidth(
        Border.surfaceSpec("popups", "border", Commons.Color.popups.border, 1), 1)
      radius: Style.cornerRadius

      Column {
        anchors.fill: parent
        anchors.topMargin: card.borderTop + root.pad
        anchors.rightMargin: card.borderRight + root.pad
        anchors.bottomMargin: card.borderBottom + root.pad
        anchors.leftMargin: card.borderLeft + root.pad
        spacing: root.rowGap

        Repeater {
          model: root.rows

          Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: index === root.selected

            width: root.rowWidth
            height: root.rowHeight
            color: row.current ? Style.selectedAccentFill : "transparent"

            Text {
              id: codeText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: root.rowPadX
              anchors.verticalCenter: parent.verticalCenter
              width: root.codeWidth
              text: row.modelData.code
              font: codeMetrics.font
              color: Util.alpha(Commons.Color.popups.text, row.current ? 1 : 0.6)
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: codeText.right
              anchors.leftMargin: root.gap
              anchors.verticalCenter: parent.verticalCenter
              width: root.nameWidth
              text: row.modelData.name
              font: nameMetrics.font
              color: Util.alpha(Commons.Color.popups.text, row.current ? 1 : 0.6)
              elide: Text.ElideRight
              maximumLineCount: 1
            }
          }
        }
      }
    }
  }
}
