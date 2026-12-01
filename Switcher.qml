import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The list of keyboard languages, shown for a moment each time the language
// changes, with the new one lit. It only watches: whatever switched the
// layout (Super + I, the bar, an xkb option like Alt + Shift) raises the same
// Hyprland event, and that event is what opens the list.
Item {
  id: root

  property bool opened: false
  property var rows: []
  property int selected: -1
  // How long the list stays after the last switch.
  property int duration: 1400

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

  readonly property int pad: Style.space(8)
  readonly property int rowPadX: Style.space(14)
  readonly property int rowPadY: Style.space(9)
  readonly property int gap: Style.space(14)
  readonly property int marker: Math.max(2, Style.space(3))
  readonly property int rowHeight: Math.max(codeMetrics.height, nameMetrics.height) + root.rowPadY * 2
  readonly property int maxNameWidth: Style.space(320)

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
  readonly property int rowWidth: root.marker + root.rowPadX + root.codeWidth + root.gap + root.nameWidth + root.rowPadX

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

    if (announced && moved && nextSelected >= 0) show()
  }

  function show() {
    if (rows.length < 2) return
    opened = true
    hideTimer.restart()
  }

  function close() {
    opened = false
    hideTimer.stop()
  }

  Component.onCompleted: {
    names.running = true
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
        // kb_layout may have gained or lost a layout.
        root.read(false)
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
    font.pixelSize: Style.font.heading
  }

  FontMetrics {
    id: nameMetrics
    font.family: Style.font.family
    font.pixelSize: Style.font.title
  }

  ShellIpc {
    target: "praxis-dev.language-switcher"
    function show(): string { root.show(); return root.opened ? "ok" : "one language" }
    function hold(): string { root.show(); hideTimer.stop(); return root.opened ? "ok" : "one language" }
    function close(): string { root.close(); return "ok" }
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
      height: card.borderTop + root.pad + root.rowHeight * root.rows.length + root.pad + card.borderBottom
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
      color: Util.alpha(Commons.Color.background, 0.97)
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
      radius: Style.cornerRadius

      Column {
        anchors.fill: parent
        anchors.topMargin: card.borderTop + root.pad
        anchors.rightMargin: card.borderRight + root.pad
        anchors.bottomMargin: card.borderBottom + root.pad
        anchors.leftMargin: card.borderLeft + root.pad

        Repeater {
          model: root.rows

          Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: index === root.selected

            width: root.rowWidth
            height: root.rowHeight
            radius: Math.min(Style.cornerRadius, Style.space(6))
            color: row.current ? Style.selectedAccentFill : "transparent"

            // The accent bar Windows puts beside the language in use.
            Rectangle {
              visible: row.current
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: root.marker
              height: Math.round(parent.height * 0.5)
              radius: width / 2
              color: Commons.Color.accent
            }

            Text {
              id: codeText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: root.marker + root.rowPadX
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
