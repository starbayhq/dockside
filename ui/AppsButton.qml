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
  Accessible.name: dock.appsButtonName
  Accessible.onPressAction: if (visible && enabled && dockWindow.shown && !dockWindow.fitFrozen) dock.openApps()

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
      id: outline
      screen: button.dockWindow.screen
      WlrLayershell.namespace: "dockside-move"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      mask: Region {}
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      anchors {
        left: button.moveEdge !== "right"
        right: button.moveEdge === "right"
        top: button.moveEdge !== "bottom"
        bottom: button.moveEdge === "bottom"
      }
      // A turn can compress a long row or let it grow again. Measure
      // against the destination without refitting the dock under the grab.
      readonly property var dockWindow: button.dockWindow
      readonly property bool vertical: button.moveEdge === "left" || button.moveEdge === "right"
      readonly property bool sameAxis: vertical === dockWindow.vertical
      readonly property int gap: dockWindow.edgeGap
      readonly property int room: sameAxis ? dockWindow.availableLength : dockWindow.edgeLength(vertical)
      readonly property var plan: button.moveEdge === dockWindow.position ? dockWindow.fit : dockWindow.movedFit(vertical, room)
      readonly property int depth: plan.slot + 2 * dockWindow.gap
      readonly property int span: Math.min(room, plan.width + 2 * gap)
      readonly property int start: (sameAxis ? dockWindow.startInset + dockWindow.rowOffset : dockWindow.barStart(vertical))
        + Math.round((room - span) / 2)
      margins.left: vertical ? 0 : start
      margins.top: vertical ? start : 0
      implicitWidth: vertical ? depth + 2 * gap : span
      implicitHeight: vertical ? span : depth + 2 * gap
      Rectangle {
        anchors.centerIn: parent
        width: outline.vertical ? outline.depth : outline.plan.width
        height: outline.vertical ? outline.plan.width : outline.depth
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
    property int pressButton: Qt.NoButton
    property bool dragged: false
    onPressed: function(event) {
      if (pressButton !== Qt.NoButton) return
      if (button.dockWindow.dragging) { event.accepted = false; return }
      pressButton = event.button
      start = Qt.point(event.x, event.y)
      dragged = false
    }
    onPositionChanged: function(event) {
      if (pressButton !== Qt.LeftButton || !(pressedButtons & Qt.LeftButton) || button.dockWindow.obscured) return
      if (!dragged && Math.hypot(event.x - start.x, event.y - start.y) >= Style.space(6)) {
        dragged = true
        button.dockWindow.resetInteraction()
        button.track(event)
      } else if (button.moving) button.track(event)
    }
    onReleased: function(event) {
      if (event.button !== pressButton) return
      pressButton = Qt.NoButton
      if (button.moving) {
        button.track(event)
        const edge = button.moveEdge
        button.moveEdge = ""
        if (edge !== button.dockWindow.position) button.dock.setOption("position", edge)
      } else if (!dragged && containsMouse) {
        if (event.button === Qt.LeftButton) button.dock.openApps()
        else button.dockWindow.menus.openSettings(button)
      }
    }
    onCanceled: {
      pressButton = Qt.NoButton
      button.moveEdge = ""
    }
  }
}
