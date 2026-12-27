import QtQuick
import "../core/Fit.js" as Fit

// A folded workspace: up to three of its icons fanned out, the first in front.
Item {
  id: stack

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  property var items: []
  property string agentState: ""
  // One of its apps asks for attention: the whole stack hops.
  property bool urgent: false
  signal clicked()

  readonly property int small: Fit.stackSize(dockWindow.iconSize)
  readonly property int step: Fit.stackStep(small)
  readonly property int rise: Math.max(1, Math.round(small * 0.1))
  readonly property int shown: Math.min(Fit.STACK_MAX, items.length)
  readonly property bool lively: visible && dock.animates && dockWindow.shown
  readonly property int lift: Math.round(small * 0.35 * (bounce.item ? bounce.item.hop : 0))
  Lazy {
    id: bounce
    wanted: stack.urgent && stack.lively
    file: Qt.resolvedUrl("Bounce.qml")
    values: ({ active: true })
  }
  readonly property int length: Fit.stackWidth(dockWindow.metrics, shown)
  implicitWidth: dockWindow.vertical ? dockWindow.slotSize : length
  implicitHeight: dockWindow.vertical ? length : dockWindow.slotSize

  // Draw the fan once and fade it as a unit. At fractional display scales
  // keep sampling each original image directly, without a rescaled texture.
  // Leave the padding around the fan out of the texture. The hit target
  // still spans the whole slot and the badge can extend beyond the image.
  Item {
    readonly property int along: stack.dockWindow.cellSide
    readonly property int span: Math.max(0, stack.length - 2 * along)
    readonly property int breadth: stack.small + Math.max(0, stack.shown - 1) * stack.rise
    readonly property int cross: Math.round((stack.dockWindow.slotSize - breadth) / 2)
      + stack.dockWindow.inward * (stack.dockWindow.iconOffset + stack.lift)
    width: stack.dockWindow.vertical ? breadth : span
    height: stack.dockWindow.vertical ? span : breadth
    x: stack.dockWindow.vertical ? cross : along
    y: stack.dockWindow.vertical ? along : cross
    layer.enabled: stack.shown > 1 && Number.isInteger(stack.dockWindow.pixelScale)

    Repeater {
      model: stack.shown
      delegate: SmoothIcon {
        required property int index
        pixels: stack.dockWindow.pixels
        readonly property string key: stack.items[index] ? stack.items[index].key : ""
        readonly property int start: index * stack.step
        readonly property int cross: (stack.dockWindow.leading ? index : stack.shown - 1 - index) * stack.rise
        x: stack.dockWindow.vertical ? cross : start
        y: stack.dockWindow.vertical ? start : cross
        z: stack.shown - index
        width: stack.small
        height: stack.small
        // Use the same decoded image as the full row, including on a
        // fractional scale. Only the on-screen dimensions need to differ.
        sourceSize: Qt.size(stack.dockWindow.iconSize * 2, stack.dockWindow.iconSize * 2)
        // Another app in this place must not wait behind the last one's icon.
        onKeyChanged: {
          source = ""
          if (key) source = Qt.binding(function() { return stack.dock.iconFor(key) })
        }
      }
    }
  }

  Loader {
    active: stack.agentState !== ""
    sourceComponent: AgentBadge {
      state: stack.agentState
      motion: stack.lively
      size: Math.round(stack.dockWindow.iconSize * 0.36)
    }
    // The badge's own size: this loader's can still be on its way there.
    readonly property real start: stack.length - (item ? item.size + item.pulseMargin : 0)
    readonly property real cross: (stack.dockWindow.slotSize - height) / 2 + stack.dockWindow.inward * (stack.small / 2 + stack.lift)
    x: stack.dockWindow.vertical ? cross : start
    y: stack.dockWindow.vertical ? start : cross
    z: 5
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: stack.clicked()
  }
}
