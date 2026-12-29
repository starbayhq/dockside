import QtQuick

// The row can drop this icon while it is being dragged. Finish the
// layout change before cancelling the drag in the dock window.
DockMouse {
  signal pickedUp(point at)
  Accessible.role: Accessible.Button
  Accessible.ignored: !enabled
  Accessible.onPressAction: if (visible && enabled && dockWindow.shown && !dockWindow.fitFrozen) picked()

  onDragged: function(at, first) {
    if (first) pickedUp(at)
    else dockWindow.dragAt = at
  }
  onDropped: function(at) { dockWindow.endDrag(at) }
  function letGo() {
    if (moved && dockWindow) Qt.callLater(dockWindow.cancelDrag)
    moved = false
  }
  onCanceled: letGo()
  Component.onDestruction: letGo()
}
