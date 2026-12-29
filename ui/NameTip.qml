import QtQuick
import qs.Commons

// The name next to the icon under the pointer.
Rectangle {
  id: tip

  required property var dockWindow
  property Item subject: null
  property string text: ""

  // Resizing a right-anchored surface under the pointer can cancel its
  // hover. Measure the longest name before the pointer enters instead.
  readonly property int nameWidth: Math.ceil(names.implicitWidth) + Look.px(20)
  readonly property int overflowWidth: Math.ceil(overflow.implicitWidth) + Look.px(20)
  Label {
    id: overflow
    visible: false
    text: tip.dockWindow.vertical ? tip.dockWindow.overflowButton.Accessible.name : ""
  }
  Label {
    id: names
    visible: false
    text: {
      const w = tip.dockWindow
      if (!w.vertical) return ""
      const keys = new Set(w.dock.pins)
      for (const win of w.dock.windows) keys.add(win.key)
      const list = []
      for (const key of keys) list.push(w.dock.nameFor(key))
      for (const label of w.dock.folderLabels) list.push(label)
      return list.join("\n")
    }
  }

  // A new label can change width while it is laid out. Walk the
  // subject's parents only when the subject or its position changes.
  readonly property real subjectCenter: dockWindow.itemCenter(subject)
  readonly property real start: {
    if (!subject) return 0
    const w = dockWindow
    const centered = Math.round(subjectCenter - w.lengthOf(tip) / 2)
    return Math.max(w.rowOffset, Math.min(w.rowOffset + w.availableLength - w.lengthOf(tip), centered))
  }
  readonly property real cross: dockWindow.leading ? dockWindow.visibleExtent + dockWindow.gap
    : dockWindow.panelDepth - dockWindow.visibleExtent - dockWindow.gap - (dockWindow.vertical ? width : height)
  x: dockWindow.vertical ? cross : start
  y: dockWindow.vertical ? start : cross
  width: Math.max(0, Math.min(dockWindow.vertical ? dockWindow.tipRoom - dockWindow.gap : dockWindow.availableLength,
    Math.ceil(label.implicitWidth) + Look.px(20)))
  height: Look.px(26)
  // The caption stays still throughout a zoom or lift. Draw it directly
  // on fractional grids and when a tall font would overrun the texture.
  layer.enabled: !!dockWindow.hoverRow && Number.isInteger(dockWindow.pixelScale)
    && label.height + 2 <= height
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
