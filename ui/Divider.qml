import QtQuick
import "../core/Colors.js" as Colors

// Keep the same whole number of device pixels throughout a slide or fold.
Item {
  id: divider

  required property var dockWindow
  width: dockWindow.vertical ? dockWindow.slotSize : 1
  height: dockWindow.vertical ? 1 : dockWindow.slotSize

  Rectangle {
    readonly property real ratio: divider.dockWindow.pixelScale
    readonly property real thickness: Colors.hairlineWidth(ratio)
    readonly property real offset: {
      if (!divider.visible) return 0
      const w = divider.dockWindow
      // Most folds slide between whole pixels. Only the nested
      // minimized divider has a second row offset to account for.
      if (Number.isInteger(ratio) && divider.parent === w.stripItem
          && Number.isInteger(w.bodyStart) && Number.isInteger(w.vertical ? divider.y : divider.x)) return 0
      const start = w.startInset + w.bodyStart + w.stripStart(divider)
      return Colors.hairlineOffset(start, ratio, thickness)
    }
    readonly property int span: Math.round(divider.dockWindow.slotSize * 0.6)
    x: divider.dockWindow.vertical ? Math.round((parent.width - width) / 2) : offset
    y: divider.dockWindow.vertical ? offset : Math.round((parent.height - height) / 2)
    width: divider.dockWindow.vertical ? span : thickness
    height: divider.dockWindow.vertical ? thickness : span
    color: divider.dockWindow.dock.theme.dividerColor
  }
}
