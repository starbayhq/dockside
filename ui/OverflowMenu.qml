pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui as Ui
import "../core/Fit.js" as Fit

// The list behind », of what doesn't fit on the dock. What each row is and does
// is in ui/Menus.qml; a right click opens the icon's own menu.
Card {
  id: menu
  objectName: "docksideOverflow"

  required property var dockWindow
  property real maxWidth: 1000
  property real maxHeight: 1000
  readonly property var dock: dockWindow.dock
  readonly property var menus: dockWindow.menus
  readonly property int margin: Look.px(6) + borderTop
  readonly property int rowHeight: Look.px(34)
  readonly property var entries: !dockWindow.fit.overflow ? [] : Fit.hidden(dockWindow.fit.source, dockWindow.fit).filter(function(e) {
    return e.kind !== "minimized" || !!menu.menus.overflowValue(e)
  })

  // What fits and what there is can change in either order, so rows and keys
  // change together, once both are there.
  readonly property var keys: entries.map(function(e) { return menu.menus.overflowKey(e, menu.menus.overflowValue(e)) })
  property var rowKeys: null
  property var rows: []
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
    var previous = rowKeys
    var selected = restoredIndex(previous, list.currentIndex)
    rowKeys = keys
    if (rows !== entries) {
      gate.reset()
      rows = entries
      Qt.callLater(list.reveal)
    }
    if (previous) list.currentIndex = selected
  }
  onKeysChanged: Qt.callLater(syncRows)
  Component.onCompleted: syncRows()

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
    Component.onCompleted: forceActiveFocus()
    function reveal() { if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain) }
    onCurrentIndexChanged: Qt.callLater(reveal)
    onHeightChanged: Qt.callLater(reveal)
    function activate(context) { reveal(); if (currentItem) currentItem.activate(context) }
    Keys.onEscapePressed: menu.menus.close()
    Keys.onReturnPressed: activate(false)
    Keys.onEnterPressed: activate(false)
    Keys.onMenuPressed: activate(true)
    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property var value: menu.menus.overflowValue(modelData)
      readonly property bool selected: ListView.isCurrentItem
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
        width: parent.width - x - Look.px(10)
        elide: Text.ElideRight
        text: menu.menus.overflowLabel(row.modelData, row.value)
        color: row.selected ? Look.selectedForeground : Look.foreground
        font.weight: row.modelData.kind === "workspace" ? Font.DemiBold : Font.Normal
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
              && pressedEntry.index === row.modelData.index && menu.restoredIndex(pressedKeys, row.index) === row.index)
            menu.menus.overflowRun(pressedEntry, event.button === Qt.RightButton, pressedValue)
        }
      }
    }
  }
  Fade { view: list; over: menu.color; atTop: true }
  Fade { view: list; over: menu.color }
}
