import QtQuick
import qs.Commons

// The button at the dock's start, for the app launcher or Omarchy's menu.
Item {
  id: button

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  width: dockWindow.cellWidth
  height: dockWindow.cellHeight

  Grid {
    id: dots
    // Whole device pixels, or the columns come out uneven on a scaled display.
    readonly property real pixel: 1 / button.dockWindow.pixelScale
    readonly property real side: Math.round(button.dockWindow.iconSize * 0.22 / pixel) * pixel
    anchors.centerIn: parent
    anchors.horizontalCenterOffset: button.dockWindow.iconOffsetX
    anchors.verticalCenterOffset: button.dockWindow.iconOffsetY
    columns: 3
    spacing: Math.round(button.dockWindow.iconSize * 0.1 / pixel) * pixel
    scale: mouse.containsMouse ? 1.15 : 1
    Behavior on scale { NumberAnimation { duration: button.dock.duration(120); easing.type: Easing.OutCubic } }
    Repeater {
      model: 9
      delegate: Rectangle {
        width: dots.side
        height: dots.side
        radius: Style.cornerRadius > 0 ? Math.max(1, Math.round(dots.side * 0.2)) : 0
        color: button.dock.ink.text
      }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(event) {
      if (event.button === Qt.LeftButton) button.dock.openApps()
      else button.dockWindow.menus.openSettings(button)
    }
  }
}
