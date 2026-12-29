pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui as Ui
import "../core/Fit.js" as Fit
import "../core/Icons.js" as Icons

// The whole dock from the keyboard, or just the items behind ».
Card {
  id: menu
  objectName: "docksideOverflow"
  Accessible.role: Accessible.PopupMenu

  required property var dockWindow
  property real maxWidth: 1000
  property real maxHeight: 1000
  readonly property var dock: dockWindow.dock
  readonly property var menus: dockWindow.menus
  readonly property bool allItems: menus.listAnchor === dockWindow.bodyItem
  readonly property int margin: Look.px(6) + borderTop
  readonly property int rowHeight: Look.px(34)
  readonly property var entries: {
    const fit = dockWindow.fit
    const items = allItems ? Fit.hidden(dockWindow.fitInput) : fit.overflow ? Fit.hidden(fit.source, fit) : []
    return items.filter(e => e.kind !== "minimized" || !!menus.overflowValue(e))
  }

  // What fits and what there is can change in either order, so rows and keys
  // change together, once both are there.
  readonly property var keys: entries.map(function(e) { return menu.menus.overflowKey(e, menu.menus.overflowValue(e)) })
  property var rowKeys: null
  property var rows: []
  function currentApp(entry) {
    const win = dock.focusedWindow
    return !!win && entry.kind === "app" && entry.key === String(win.ws) && menus.overflowValue(entry)?.key === win.key
  }
  function restoredIndex(previous, index) {
    const selected = previous && previous[index]
    if (!selected) return -1
    // Two folders can be alike. Without a change in the list each keeps its
    // place, after one there is no telling which of them moved.
    if (previous === keys || (previous.length === keys.length && previous.every((key, i) => key === keys[i]))) return index
    const next = keys.indexOf(selected)
    return previous.indexOf(selected) === previous.lastIndexOf(selected)
      && next === keys.lastIndexOf(selected) ? next : -1
  }
  function syncRows() {
    if (rowKeys === keys || !menus.overflowOpen) return
    if (!entries.length) { menus.close(); return }
    var previous = rowKeys
    var selected = restoredIndex(previous, list.currentIndex)
    rowKeys = keys
    if (rows !== entries) {
      gate.reset()
      rows = entries
      Qt.callLater(list.reveal)
    }
    if (previous) list.currentIndex = selected
    else {
      // Start at the focused app if it is in this list. From here on
      // follow the user's selection, even when focus changes.
      const app = rows.findIndex(currentApp)
      const ws = String(dockWindow.monitorWs)
      list.currentIndex = app >= 0 ? app : Math.max(0, rows.findIndex(e => e.kind === "workspace" && e.key === ws))
      list.positionViewAtIndex(list.currentIndex, ListView.Center)
    }
  }
  onKeysChanged: Qt.callLater(syncRows)
  // Revealing a hidden dock can refresh its deferred rows in the same turn.
  Component.onCompleted: Qt.callLater(syncRows)
  onVisibleChanged: if (visible) {
    gate.reset()
    list.forceActiveFocus()
    Qt.callLater(list.reveal)
  }

  width: Math.max(1, Math.min(maxWidth, Look.px(280)))
  height: Math.max(1, Math.min(maxHeight, entries.length * rowHeight + 2 * margin))

  // Rows that come under a resting pointer must not take the selection.
  Ui.PointerMoveGate { id: gate; referenceItem: menu }

  ListView {
    id: list
    anchors.fill: parent
    anchors.margins: menu.margin
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: menu.rows
    keyNavigationWraps: true
    // A wheel or touch scroll can leave the old choice out of sight.
    onMovementStarted: currentIndex = -1
    Component.onCompleted: forceActiveFocus()
    function reveal() { if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain) }
    onCurrentIndexChanged: Qt.callLater(reveal)
    onHeightChanged: Qt.callLater(reveal)
    function activate(context) { reveal(); if (currentItem) currentItem.activate(context) }
    Keys.onEscapePressed: menu.menus.close()
    Keys.onReturnPressed: activate(false)
    Keys.onEnterPressed: activate(false)
    Keys.onSpacePressed: activate(false)
    Keys.onMenuPressed: activate(true)
    Keys.onRightPressed: activate(true)
    Keys.onPressed: function(event) {
      if (!count) return
      if (event.key === Qt.Key_F10 && event.modifiers === Qt.ShiftModifier) {
        event.accepted = true
        activate(true)
        return
      }
      const page = Math.max(1, Math.floor(height / menu.rowHeight) - 1)
      var target
      if (event.key === Qt.Key_Home) target = 0
      else if (event.key === Qt.Key_End) target = count - 1
      else if (currentIndex < 0 && (event.key === Qt.Key_Up || event.key === Qt.Key_Down
          || event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown)) {
        // Resume on the page the user scrolled to, skipping partial rows.
        const top = contentY - originY
        const first = event.key === Qt.Key_Down || event.key === Qt.Key_PageUp
        const start = Math.ceil(top / menu.rowHeight), end = Math.floor((top + height) / menu.rowHeight) - 1
        const index = start > end ? Math.floor((top + height / 2) / menu.rowHeight) : first ? start : end
        target = Math.max(0, Math.min(count - 1, index))
      } else if (event.key === Qt.Key_PageUp) target = Math.max(0, currentIndex - page)
      else if (event.key === Qt.Key_PageDown) target = Math.min(count - 1, currentIndex + page)
      else return
      event.accepted = true
      if (moving) cancelFlick()
      gate.reset()
      currentIndex = target
      Qt.callLater(list.reveal)
    }
    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property var value: menu.menus.overflowValue(modelData)
      readonly property bool selected: ListView.isCurrentItem
      readonly property bool checked: menu.currentApp(modelData)
      function activate(context) {
        // It may already show what took its place, before syncRows has run.
        if (menu.restoredIndex(menu.rowKeys, index) !== index) return
        if (menu.rowKeys[index] === menu.menus.overflowKey(modelData, value))
          menu.menus.overflowRun(modelData, context, value)
      }
      width: list.width
      height: menu.rowHeight
      radius: Style.cornerRadius
      color: selected ? Look.selectedBackground : "transparent"
      Accessible.role: Accessible.MenuItem
      Accessible.name: label.text
      Accessible.description: modelData.kind === "folder" ? value?.path || "" : ""
      Accessible.selectable: true
      Accessible.selected: selected
      Accessible.focused: selected && list.activeFocus
      Accessible.checkable: modelData.kind === "app"
      Accessible.checked: checked
      Accessible.onPressAction: row.activate(false)
      SmoothIcon {
        x: Look.px(10)
        anchors.verticalCenter: parent.verticalCenter
        width: Look.px(18)
        height: width
        source: menu.menus.overflowIcon(row.modelData, row.value)
      }
      Label {
        id: label
        x: Look.px(36)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - x - Look.px(row.checked ? 32 : 10))
        elide: row.modelData.kind === "folder" ? Text.ElideMiddle : Text.ElideRight
        text: menu.menus.overflowLabel(row.modelData, row.value)
        color: row.selected ? Look.selectedForeground : Look.foreground
        font.weight: row.modelData.kind === "workspace" ? Font.DemiBold : Font.Normal
      }
      Label {
        visible: row.checked
        anchors.right: parent.right
        anchors.rightMargin: Look.px(10)
        anchors.verticalCenter: parent.verticalCenter
        Accessible.ignored: true
        text: Icons.glyph("check")
        size: Look.px(13)
        color: row.selected ? Look.selectedAccent : Look.accent
      }
      MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPositionChanged: function(event) { if (gate.moved(mouse, event)) list.currentIndex = row.index }
        property var pressedEntry
        property var pressedValue
        property var pressedKeys
        onPressed: { pressedEntry = row.modelData; pressedValue = row.value; pressedKeys = menu.rowKeys }
        onClicked: function(event) {
          if (pressedEntry.kind === row.modelData.kind && pressedEntry.key === row.modelData.key
              && pressedEntry.index === row.modelData.index && menu.restoredIndex(pressedKeys, row.index) === row.index) {
            if (event.button === Qt.RightButton) list.currentIndex = row.index
            menu.menus.overflowRun(pressedEntry, event.button === Qt.RightButton, pressedValue)
          }
        }
      }
    }
  }
  Fade { view: list; over: menu.color; selection: list.currentItem; atTop: true }
  Fade { view: list; over: menu.color; selection: list.currentItem }
}
