import QtQuick

// Translate the artwork without moving its hit target. A hop already
// supplies eased, pixel-rounded positions, so apply those directly.
Item {
  id: plane
  required property var dockWindow
  required property int distance
  property bool animate: dockWindow.dock.animates

  width: parent.width
  height: parent.height
  x: distance * dockWindow.inwardX
  y: distance * dockWindow.inwardY
  Behavior on x {
    enabled: plane.dockWindow.vertical && plane.animate
    XAnimator { duration: plane.dockWindow.dock.duration(140); easing.type: Easing.OutCubic }
  }
  Behavior on y {
    enabled: !plane.dockWindow.vertical && plane.animate
    YAnimator { duration: plane.dockWindow.dock.duration(140); easing.type: Easing.OutCubic }
  }
}
