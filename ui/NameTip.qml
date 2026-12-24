import QtQuick
import qs.Commons

// The name next to the icon under the pointer.
Rectangle {
  id: tip

  required property var dockWindow
  property Item subject: null
  property string text: ""

  readonly property real start: {
    if (!subject) return 0
    const w = dockWindow
    const centered = Math.round(w.itemCenter(subject) - w.lengthOf(tip) / 2)
    return Math.max(0, Math.min(w.panelLength - w.lengthOf(tip), centered))
  }
  readonly property real cross: dockWindow.leading ? dockWindow.visibleExtent + dockWindow.gap
    : dockWindow.panelDepth - dockWindow.visibleExtent - dockWindow.gap - (dockWindow.vertical ? width : height)
  x: dockWindow.vertical ? cross : start
  y: dockWindow.vertical ? start : cross
  width: Math.max(0, Math.min(dockWindow.vertical ? dockWindow.tipRoom - dockWindow.gap : dockWindow.width,
    Math.ceil(label.implicitWidth) + Look.px(20)))
  height: Look.px(26)
  radius: Math.min(Style.cornerRadius, height / 2)
  color: Look.opaque
  border.width: 1
  border.color: Look.edge

  Label {
    id: label
    anchors.centerIn: parent
    width: Math.max(0, parent.width - Look.px(20))
    horizontalAlignment: Text.AlignHCenter
    text: tip.text
    elide: Text.ElideRight
  }
}
