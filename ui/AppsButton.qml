import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "../core/Config.js" as Config

// The button at the dock's start, for the app launcher or Omarchy's menu.
Item {
  id: button

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  width: dockWindow.cellWidth
  height: dockWindow.cellHeight
  Accessible.role: Accessible.Button
  Accessible.name: dock.t("overflow.apps")
  Accessible.onPressAction: dock.openApps()

  // Dragging the button moves the whole dock. Leave it on its original
  // edge until the drop so it keeps the grab.
  property string moveEdge: ""
  readonly property bool moving: moveEdge !== ""
  function track(event) {
    const w = dockWindow, p = mapToItem(w.contentItem, event.x, event.y)
    if (w.screen) moveEdge = Config.nearestEdge(w.screenX + p.x, w.screenY + p.y,
      w.screen.width, w.screen.height, dock.positions)
  }

  Loader {
    active: button.moving
    sourceComponent: PanelWindow {
      screen: button.dockWindow.screen
      WlrLayershell.namespace: "dockside-move"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      mask: Region {}
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      anchors {
        left: button.moveEdge === "left"
        right: button.moveEdge === "right"
        top: button.moveEdge === "top"
        bottom: button.moveEdge === "bottom"
      }
      readonly property bool vertical: anchors.left || anchors.right
      readonly property int gap: button.dockWindow.edgeGap
      readonly property int length: button.dockWindow.fit.width
      readonly property int depth: button.dockWindow.dockThickness
      implicitWidth: screen ? Math.min(screen.width, (vertical ? depth : length) + 2 * gap) : 0
      implicitHeight: screen ? Math.min(screen.height, (vertical ? length : depth) + 2 * gap) : 0
      Rectangle {
        anchors.fill: parent
        anchors.margins: button.dockWindow.edgeGap
        radius: button.dock.radius
        color: Util.alpha(button.dock.ink.accent, 0.18)
        border.color: button.dock.ink.accent
        border.width: Math.max(1, Style.normalBorderWidth)
      }
    }
  }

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
    // Only the dots scale. The mouse area and drag threshold stay on the button.
    Behavior on scale {
      enabled: button.dock.animates
      ScaleAnimator { duration: button.dock.duration(120); easing.type: Easing.OutCubic }
    }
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
    cursorShape: button.moving ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    property point start
    property bool dragged: false
    onPressed: function(event) {
      if (!button.moving) { start = Qt.point(event.x, event.y); dragged = false }
    }
    onPositionChanged: function(event) {
      if (!(pressedButtons & Qt.LeftButton) || button.dockWindow.obscured) return
      if (!dragged && Math.hypot(event.x - start.x, event.y - start.y) >= Style.space(6)) {
        dragged = true
        button.dockWindow.resetInteraction()
        button.track(event)
      } else if (button.moving) button.track(event)
    }
    onReleased: function(event) {
      if (event.button !== Qt.LeftButton || !button.moving) return
      button.track(event)
      const edge = button.moveEdge
      button.moveEdge = ""
      if (edge !== button.dockWindow.position) button.dock.setOption("position", edge)
    }
    onCanceled: button.moveEdge = ""
    onClicked: function(event) {
      if (dragged) return
      if (event.button === Qt.LeftButton) button.dock.openApps()
      else button.dockWindow.menus.openSettings(button)
    }
  }
}
