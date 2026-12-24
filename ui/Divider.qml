import QtQuick
import "../core/Colors.js" as Colors

// A line between two parts of the dock, one device pixel wide on any scale.
Item {
  id: divider

  required property var dockWindow
  width: dockWindow.vertical ? dockWindow.slotSize : 1
  height: dockWindow.vertical ? 1 : dockWindow.slotSize

  Rectangle {
    readonly property var line: divider.visible
      ? Colors.hairline(divider.dockWindow.bodyStart + divider.dockWindow.stripStart(divider), divider.dockWindow.pixelScale)
      : ({ offset: 0, width: 1 })
    readonly property int span: Math.round(divider.dockWindow.slotSize * 0.6)
    x: divider.dockWindow.vertical ? Math.round((parent.width - width) / 2) : line.offset
    y: divider.dockWindow.vertical ? line.offset : Math.round((parent.height - height) / 2)
    width: divider.dockWindow.vertical ? span : line.width
    height: divider.dockWindow.vertical ? line.width : span
    color: divider.dockWindow.dock.theme.dividerColor
  }
}
