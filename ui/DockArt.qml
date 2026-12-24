import QtQuick

// The picture of an icon on the dock: raised above the marks, and with the
// effect picked for the one under the pointer.
Item {
  id: art

  required property var dockWindow
  property bool hovered: false
  // Something is about to be dropped on it.
  property bool target: false
  readonly property var dock: dockWindow.dock
  readonly property string hover: hovered ? dock.config.hover : ""
  default property alias picture: holder.data

  anchors.centerIn: parent
  width: dockWindow.iconSize
  height: width
  scale: target || hover === "scale" ? 1.15 : 1
  transformOrigin: dockWindow.popOrigin
  property real lift: hover === "lift" ? Math.round(width * 0.18) : 0
  anchors.horizontalCenterOffset: (dockWindow.iconOffset + lift) * dockWindow.inwardX
  anchors.verticalCenterOffset: (dockWindow.iconOffset + lift) * dockWindow.inwardY
  Behavior on lift { NumberAnimation { duration: art.dock.duration(140); easing.type: Easing.OutCubic } }
  Behavior on scale { NumberAnimation { duration: art.dock.duration(120); easing.type: Easing.OutCubic } }

  Loader {
    active: art.hover === "glow" || art.target
    anchors.centerIn: parent
    sourceComponent: Rectangle {
      width: art.width * 1.2
      height: width
      radius: width / 2
      color: art.dock.ink.accent
      opacity: 0.28
    }
  }
  Item { id: holder; anchors.fill: parent }
}
