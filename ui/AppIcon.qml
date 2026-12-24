import QtQuick
import "../core/Windows.js" as Windows

// An app on its workspace: its icon and a dot for each window, a bar for the
// focused one. A click brings the app's next window forward, a right click its
// menu, a drag takes its windows to another workspace.
Item {
  id: icon

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  required property var ink
  required property string key
  // { key, windows }, null while the icon goes away.
  property var item: null
  required property int ws

  readonly property var windows: item ? item.windows : []
  readonly property var marks: Windows.windowMarks(windows)
  readonly property int size: dockWindow.iconSize
  width: dockWindow.cellWidth
  height: dockWindow.cellHeight

  // Not under a folded stack, where a MouseArea still notices the pointer.
  readonly property bool hovered: mouse.containsMouse && enabled && !dockWindow.dragging
  readonly property string hoverStyle: hovered ? dock.config.hover : ""
  onHoveredChanged: dockWindow.hoverIcon(hovered ? icon : null, hovered ? dock.nameFor(key) : "")

  // One of its windows asked for attention and has not been seen since: "pulse"
  // at first, then only marked.
  readonly property string attention: dock.config.attention
  readonly property string urgency: attention !== "off" && windows.length ? Windows.windowUrgency(windows, dock.urgent) : ""
  readonly property bool lively: visible && dock.animates && dockWindow.shown
  readonly property bool pulses: urgency !== "" && attention === "pulse"

  Loader {
    active: icon.pulses || icon.hoverStyle === "glow"
    anchors.centerIn: image
    sourceComponent: Rectangle {
      id: glow
      width: icon.size * 1.2
      height: width
      radius: width / 2
      color: icon.pulses ? icon.ink.warning : icon.ink.accent
      property real pulse: 0
      opacity: !icon.pulses ? 0.28 : pulsing.running ? 0.15 + 0.3 * pulse : 0.3
      SequentialAnimation on pulse {
        id: pulsing
        running: icon.urgency === "pulse" && icon.lively
        loops: Animation.Infinite
        NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 600; easing.type: Easing.InOutSine }
      }
    }
  }
  Lazy {
    id: bounce
    wanted: icon.urgency !== "" && icon.attention === "bounce" && icon.lively
    file: Qt.resolvedUrl("Bounce.qml")
    values: ({ active: true })
  }

  SmoothIcon {
    id: image
    pixels: icon.dockWindow.pixels
    anchors.centerIn: parent
    width: icon.size
    height: icon.size
    source: icon.dock.iconFor(icon.key)
    opacity: icon.dockWindow.dragKey === icon.key && icon.dockWindow.dragWs === icon.ws ? 0.25 : 1
    scale: icon.hoverStyle === "scale" ? 1.15 : 1
    transformOrigin: icon.dockWindow.popOrigin
    readonly property real hop: bounce.item ? bounce.item.hop : 0
    property real lift: (icon.hoverStyle === "lift" ? Math.round(icon.size * 0.18) : 0) + Math.round(icon.size * 0.35 * hop)
    anchors.horizontalCenterOffset: (icon.dockWindow.iconOffset + lift) * icon.dockWindow.inwardX
    anchors.verticalCenterOffset: (icon.dockWindow.iconOffset + lift) * icon.dockWindow.inwardY
    Behavior on lift { enabled: image.hop === 0; NumberAnimation { duration: icon.dock.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: icon.dock.duration(120); easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: icon.dock.duration(160) } }
  }

  // The coding agent in its windows: its state on a badge, and its own icon in
  // the corner, unless the app is that agent.
  readonly property var agent: dock.agentSummary(windows)
  Loader {
    active: !!icon.agent.agent && icon.key !== "omarchy-agent-" + icon.agent.agent && icon.key !== "org.omarchy." + icon.agent.agent
    x: image.x - width * 0.2
    y: image.y + image.height - height * 0.8
    width: Math.round(icon.size * 0.46)
    height: width
    z: 2
    sourceComponent: SmoothIcon {
      anchors.fill: parent
      source: icon.dock.agentLogo(icon.agent.agent)
    }
  }
  Lazy {
    wanted: icon.agent.state !== ""
    z: 2
    x: image.x + image.width - width * 0.7
    y: image.y - height * 0.3
    file: Qt.resolvedUrl("AgentBadge.qml")
    values: ({
      state: Qt.binding(function() { return icon.agent.state }),
      count: Qt.binding(function() { return icon.agent.count }),
      size: Qt.binding(function() { return Math.round(icon.size * 0.42) }),
      motion: Qt.binding(function() { return icon.lively })
    })
  }

  DockRow {
    id: dots
    vertical: icon.dockWindow.vertical
    readonly property int dot: icon.dockWindow.spacing.dot
    readonly property real cross: icon.dockWindow.leading ? icon.dockWindow.indicatorMargin
      : icon.dockWindow.slotSize - icon.dockWindow.indicatorMargin - dot
    x: vertical ? cross : (parent.width - width) / 2
    y: vertical ? (parent.height - height) / 2 : cross
    spacing: 3
    Repeater {
      model: icon.marks.count
      delegate: Rectangle {
        required property int index
        readonly property bool bar: index === icon.marks.bar
        property real length: bar ? 10 : dots.dot
        width: dots.vertical ? dots.dot : length
        height: dots.vertical ? length : dots.dot
        radius: icon.dock.radius > 0 ? dots.dot / 2 : 0
        color: bar ? icon.ink.accent : icon.ink.text
        Behavior on length { NumberAnimation { duration: icon.dock.duration(160); easing.type: Easing.OutCubic } }
      }
    }
  }

  IconMouse {
    id: mouse
    dockWindow: icon.dockWindow
    onPicked: if (icon.item) icon.dock.activate(icon.item)
    onMenu: if (icon.item) icon.dockWindow.menus.openApp(icon, icon.item, icon.ws)
    onDragged: function(at) { icon.dockWindow.startDrag(at, icon.key, icon.ws, -1, -1) }
  }
}
