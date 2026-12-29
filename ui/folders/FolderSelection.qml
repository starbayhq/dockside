import QtQuick
import qs.Commons
import qs.Ui as Ui
import "../../core/Folders.js" as Folders

// One selection across the fan, grid and list. Enter follows the exact
// file picked up by the keyboard. Quick Look follows its path across saves.
Item {
  id: selection

  required property var popup
  required property var pane   // GridView, ListView or null for the fan
  required property int columns
  required property int pageSize
  focus: true

  property var rows: []
  property var selectedEntry: null
  property bool byKey: false
  property var lookEntry: null
  readonly property int count: popup.view === "fan" ? Math.min(rows.length, popup.fanShown) : rows.length

  function reset(keyboard) {
    hover.clear()
    byKey = keyboard
    selectedEntry = null
    lookEntry = null
  }
  function select(entry, keyboard) {
    hover.clear()
    byKey = keyboard
    selectedEntry = entry
    if (lookEntry) lookEntry = entry
    if (keyboard) {
      gate.reset()
      Qt.callLater(selection.reveal)
    }
  }
  function toggleLook() { lookEntry = lookEntry ? null : selectedEntry }
  function previewIndex() { return rows.findIndex(e => e.path === selection.lookEntry.path) }

  // A partial scan or tight screen can temporarily turn a fan into a
  // grid. When the fan returns some of the same files may now be hidden.
  onCountChanged: {
    if (selectedEntry && rows.indexOf(selectedEntry) >= count) selectedEntry = null
    if (lookEntry && previewIndex() >= count) lookEntry = null
  }

  function offset() { return pane ? pane.contentY - pane.originY : 0 }
  function restoreScroll(path, y) {
    if (!visible || popup.here !== path || popup.loading || !pane || (byKey && selectedEntry)) return
    pane.forceLayout()
    Util.clampContentY(pane, pane.originY + y)
  }
  function reveal() {
    if (!byKey || !selectedEntry || !pane) return
    const index = rows.indexOf(selectedEntry)
    pane.forceLayout()
    if (index >= 0 && index < pane.count) pane.positionViewAtIndex(index, ListView.Contain)
  }
  // Scrolling can take the selection off screen. Revealing a keyboard
  // selection uses positionViewAtIndex, which doesn't start a flick.
  function scrolling() {
    if (!byKey) return
    byKey = false
    selectedEntry = null
  }

  // Keep the delegates and their selection for thumbnail-only updates.
  function updateRows(entries, restore) {
    if (!restore && Folders.sameFolderRows(rows, entries)) return
    const old = selectedEntry
    const y = restore ? (restore.view === popup.view ? restore.offset : 0)
      : rows.length && entries.length ? offset() : 0
    selectedEntry = null
    rows = entries
    if (restore?.keyboard) {
      const folder = rows.find((e, i) => i < count && e.dir && e.path === restore.path && e.node === restore.node)
      select(folder || null, true)
    } else if (old && !selectedEntry) {
      selectedEntry = rows.find((e, i) => i < count && Folders.sameFolderEntry(e, old)) || null
    }
    // Wait for the grid's new origin and column count to settle.
    if (byKey && selectedEntry) Qt.callLater(selection.reveal)
    else if (y > 0) Qt.callLater(selection.restoreScroll, popup.here, y)
    if (lookEntry) {
      const updated = rows.find((e, i) => i < count && e.path === selection.lookEntry.path)
      if (!Folders.sameFolderEntry(updated, lookEntry)) lookEntry = updated || null
    }
  }

  // Crossing other rows on the way to Quick Look shouldn't change
  // the file. Only actual pointer movement takes over from the keyboard.
  Ui.PointerMoveGate { id: gate; referenceItem: selection.popup }
  Timer {
    id: hover
    interval: 75
    property Item candidate: null
    function clear() { stop(); candidate = null }
    function apply() {
      const mouse = candidate
      clear()
      if (mouse?.visible && mouse.containsMouse && mouse.entry && !selection.popup.held)
        selection.select(mouse.entry, false)
    }
    onTriggered: apply()
  }
  function point(mouse, event) {
    if (event) {
      if (!mouse.entry || !gate.moved(mouse, event)) return
    } else if (!mouse.containsMouse || byKey) {
      if (hover.candidate === mouse) hover.clear()
      return
    }
    if (!mouse.entry || !mouse.visible || popup.held) return
    if (!byKey && !lookEntry && !selectedEntry) return select(mouse.entry, false)
    if (!byKey && mouse.entry === selectedEntry) return hover.clear()
    hover.candidate = mouse
    hover.restart()
  }
  function rowChanged(mouse) {
    if (hover.candidate === mouse) hover.clear()
    // A rescan under a resting pointer must leave the preview alone.
    if (mouse.containsMouse && !byKey) selectedEntry = mouse.entry
  }

  function navigate(key) {
    if (!count || popup.loading) return false
    let index = rows.indexOf(selectedEntry)
    if (key === Qt.Key_Home) index = 0
    else if (key === Qt.Key_End) index = count - 1
    else {
      let across = 0, down = 0
      if (key === Qt.Key_Up) down = -1
      else if (key === Qt.Key_Down) down = 1
      else if (key === Qt.Key_PageUp) down = -Math.max(1, pageSize - 1)
      else if (key === Qt.Key_PageDown) down = Math.max(1, pageSize - 1)
      else if (popup.view === "grid" && key === Qt.Key_Left) across = -1
      else if (popup.view === "grid" && key === Qt.Key_Right) across = 1
      else return false
      // Only a top dock fans down.
      if (!pane && popup.dockWindow.position !== "top") down = -down
      if (index < 0 && byKey && lookEntry) index = previewIndex()
      index = Folders.fileStep(index, count, columns, across, down)
    }
    select(rows[index], true)
    return true
  }

  Keys.onPressed: function(event) {
    if (popup.held || !visible) return
    const key = event.key, mods = event.modifiers
    if (popup.preview && mods === Qt.ControlModifier && popup.preview.scrollText(key)) {
      event.accepted = true
      return
    }
    if (key === Qt.Key_Space) {
      if (!event.isAutoRepeat) {
        if (!lookEntry) hover.apply()
        toggleLook()
      }
    } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
      if (!event.isAutoRepeat) {
        if ((mods & Qt.ControlModifier) || (!popup.loading && !byKey)) popup.openFolder()
        else if (!popup.loading && selectedEntry) popup.open(selectedEntry)
      }
    } else if (key === Qt.Key_Escape) {
      if (lookEntry) lookEntry = null
      else popup.dockWindow.closeFolder()
    } else if (popup.nested && (key === Qt.Key_Backspace || (key === Qt.Key_Left && mods & Qt.AltModifier))) {
      popup.back()
    } else if (mods & (Qt.AltModifier | Qt.ControlModifier | Qt.MetaModifier) || !navigate(key)) return
    event.accepted = true
  }
}
