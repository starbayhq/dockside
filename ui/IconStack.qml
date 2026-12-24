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
  readonly property int length: Fit.stackWidth(dockWindow.fit, shown)
  implicitWidth: dockWindow.vertical ? dockWindow.slotSize : length
  implicitHeight: dockWindow.vertical ? length : dockWindow.slotSize

  Repeater {
    model: stack.shown
    delegate: SmoothIcon {
      required property int index
      pixels: stack.dockWindow.pixels
      readonly property string key: stack.items[index] ? stack.items[index].key : ""
      readonly property real start: stack.dockWindow.fit.side + index * stack.step
      readonly property real cross: Math.round((stack.dockWindow.slotSize - stack.small) / 2
        + stack.dockWindow.inward * (stack.dockWindow.iconOffset + (index - (stack.shown - 1) / 2) * stack.rise + stack.lift))
      x: stack.dockWindow.vertical ? cross : start
      y: stack.dockWindow.vertical ? start : cross
      z: stack.shown - index
      width: stack.small
      height: stack.small
      // Another app in this place must not wait behind the last one's icon.
      onKeyChanged: {
        source = ""
        if (key) source = Qt.binding(function() { return stack.dock.iconFor(key) })
      }
    }
  }

  Lazy {
    wanted: stack.agentState !== ""
    file: Qt.resolvedUrl("AgentBadge.qml")
    values: ({
      state: Qt.binding(function() { return stack.agentState }),
      motion: Qt.binding(function() { return stack.lively }),
      size: Qt.binding(function() { return Math.round(stack.dockWindow.iconSize * 0.36) })
    })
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
