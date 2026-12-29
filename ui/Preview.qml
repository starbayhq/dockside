import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "../core/Previews.js" as Previews

// A live picture of a workspace: its windows where they are on screen, the one
// used last on top. A click on a window focuses it, one around them goes to the
// workspace. Nothing is captured once it is gone.
Item {
  id: preview

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  // The Section it shows.
  property Item section: null
  readonly property int ws: section ? section.ws : -1

  // Its own display. An empty workspace takes only the shape from this one.
  readonly property var workspace: Hyprland.workspaces.values.find(function(w) { return w.id === preview.ws }) || null
  readonly property var monitor: workspace && workspace.monitor === dockWindow.monitor ? workspace.monitor : null
  readonly property string elsewhere: workspace && workspace.monitor && !monitor ? workspace.monitor.name : ""
  readonly property var area: monitor && monitor.width > 0 && monitor.height > 0 ? Previews.monitorArea({
    x: monitor.x, y: monitor.y, width: monitor.width, height: monitor.height, scale: monitor.scale,
    transform: monitor.lastIpcObject ? monitor.lastIpcObject.transform || 0 : 0
  }) : dockWindow.area || { x: 0, y: 0, width: 16, height: 9 }

  readonly property int pad: dockWindow.previewPad
  property real maxWidth: dockWindow.width
  property real maxHeight: dockWindow.previewHeight + 2 * pad
  readonly property var size: Previews.fitSize(area.width, area.height,
    Math.min(dockWindow.previewWidth, maxWidth - 2 * pad),
    Math.min(dockWindow.previewHeight, maxHeight - 2 * pad))
  readonly property int boxWidth: Math.round(size.width)
  readonly property int boxHeight: Math.round(size.height)
  readonly property int badgeSize: Math.round(dockWindow.iconSize * 0.42)

  // The same ID can be an empty slot at home and a visitor on another
  // display. Follow this section's app groups, including those in overflow.
  readonly property var windows: {
    const list = []
    if (section && !elsewhere) {
      for (const app of section.items) for (const w of app.windows) list.push(dock.withPlace(w))
    }
    return list
  }
  readonly property var byAddress: {
    var map = {}
    windows.forEach(function(w) { map[w.address] = w })
    return map
  }
  // Tiles go by address, so a window that moves keeps its picture.
  readonly property var layout: Previews.previewLayout(windows, area, boxWidth, boxHeight, 3)
  readonly property var places: {
    var map = {}
    layout.forEach(function(t) { map[t.address] = t })
    return map
  }
  KeyedModel { id: tiles }
  onLayoutChanged: tiles.sync(layout.map(function(t) { return t.address }))
  function refresh() { if (section) Hyprland.refreshToplevels() }
  onSectionChanged: Qt.callLater(preview.refresh)
  Component.onCompleted: { tiles.sync(layout.map(function(t) { return t.address })); Qt.callLater(preview.refresh) }

  // Both this display and the workspace's own have to be on.
  readonly property bool mayCapture: dockWindow.canPreview && dock.outputs.mayCapture(dockWindow.monitor) && dock.outputs.mayCapture(monitor)
  readonly property var captures: mayCapture ? Previews.previewCaptures(layout, byAddress, monitor, boxWidth, boxHeight) : ({})
  readonly property bool pictures: layout.length > 0
  property bool counted: false
  function count() {
    if (counted === pictures) return
    counted = pictures
    dock.outputs.viewers += counted ? 1 : -1
  }
  onPicturesChanged: count()
  Component.onDestruction: if (counted) dock.outputs.viewers--

  width: boxWidth + pad * 2
  height: boxHeight + pad * 2
  visible: !!section
  opacity: section ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: preview.dock.duration(140); easing.type: Easing.OutCubic } }

  HoverHandler { onHoveredChanged: preview.dockWindow.previewHovered(hovered) }

  Card { anchors.fill: parent }

  Rectangle {
    id: box
    x: preview.pad
    y: preview.pad
    width: preview.boxWidth
    height: preview.boxHeight
    color: Commons.Color.background
    clip: true

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: { preview.dockWindow.goTo(preview.ws); preview.dockWindow.closePreview() }
    }

    Repeater {
      model: tiles
      delegate: Item {
        id: tile
        required property string key
        readonly property var place: preview.places[key] || { x: 0, y: 0, width: 1, height: 1, z: 0 }
        readonly property var win: preview.byAddress[key] || null
        x: place.x
        y: place.y
        // Above the box, the one used last on top.
        z: 1 / (1 - place.z)
        width: place.width
        height: place.height
        // A clip alone still submits offscreen artwork. Keep the keyed
        // tiles and their geometry as a scrolling workspace moves.
        readonly property bool inView: Previews.tileInView(place, preview.boxWidth, preview.boxHeight, 1)
        visible: inView || badgeLoader.active

        Rectangle {
          anchors.fill: parent
          radius: Style.cornerRadius > 0 ? 3 : 0
          color: Util.alpha(Commons.Color.foreground, 0.08)
          Image {
            anchors.centerIn: parent
            readonly property int side: Math.min(parent.width, parent.height) * 0.4
            width: side
            height: side
            sourceSize.width: side * 2
            sourceSize.height: side * 2
            source: tile.inView && side > 0 && tile.win ? preview.dock.iconFor(tile.win.key) : ""
            visible: !capture.item || !capture.item.blended
            asynchronous: true
          }
        }

        Loader {
          id: capture
          anchors.centerIn: parent
          readonly property var toplevel: preview.captures[tile.key] || null
          active: !!toplevel
          sourceComponent: ScreencopyView {
            captureSource: capture.toplevel
            live: !!captureSource
            constraintSize: Qt.size(tile.width * 2, tile.height * 2)
            readonly property var frame: sourceSize.width > 0 && sourceSize.height > 0
              ? Previews.fitSize(sourceSize.width, sourceSize.height, tile.width, tile.height) : tile
            width: frame.width
            height: frame.height
            // The render thread commits opacity at the end. If content
            // returns during a fade, the old value can still be 1.
            readonly property bool blended: hasContent && !fade.running && opacity === 1
            opacity: hasContent ? 1 : 0
            Behavior on opacity {
              enabled: preview.dock.animates
              OpacityAnimator { id: fade; duration: preview.dock.duration(160) }
            }
          }
        }

        Rectangle {
          anchors.fill: parent
          radius: Style.cornerRadius > 0 ? 3 : 0
          color: "transparent"
          border.width: mouse.containsMouse ? 2 : 1
          border.color: mouse.containsMouse ? Look.accent : Util.alpha(Commons.Color.foreground, 0.15)
        }

        Loader {
          id: badgeLoader
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 4
          readonly property string agentState: tile.win
            && Previews.badgeInView(tile.place, preview.boxWidth, preview.boxHeight, preview.badgeSize, anchors.margins)
            ? preview.dock.agentState([tile.win]) : ""
          active: agentState !== ""
          sourceComponent: AgentBadge {
            state: badgeLoader.agentState
            size: preview.badgeSize
            motion: preview.dock.animates
          }
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { if (tile.win) preview.dock.focusWindow(tile.win); preview.dockWindow.closePreview() }
        }
      }
    }

    Label {
      anchors.centerIn: parent
      visible: !preview.pictures
      text: preview.elsewhere ? preview.dock.t("preview.onDisplay", preview.elsewhere) : preview.dock.t("preview.empty")
      width: Math.max(0, parent.width - 2 * preview.pad)
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      opacity: 0.55
    }
  }

  // Which workspace it is.
  Rectangle {
    x: box.x + Look.px(6)
    y: box.y + Look.px(6)
    width: Math.max(height, Math.ceil(number.implicitWidth) + Look.px(10))
    height: Look.px(20)
    radius: Look.px(4)
    color: Look.opaque
    border.width: 1
    border.color: Look.edge
    Label { id: number; anchors.centerIn: parent; text: preview.dockWindow.workspaceLabel(preview.ws); font.weight: Font.DemiBold; size: Style.font.bodySmall }
  }
}
