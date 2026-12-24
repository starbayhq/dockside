import QtQuick
import qs.Commons

// The dock's soft shadow, inside the gap it keeps from the screen's edge. Only
// drawn around the card: under a see-through one it would darken all of it.
Item {
  id: shadow

  required property var dockWindow
  required property Rectangle card
  readonly property int spread: Math.min(dockWindow.edgeGap, Math.max(1, Style.spacing.sm))

  Repeater {
    model: shadow.spread
    delegate: Rectangle {
      required property int index
      anchors.fill: parent
      anchors.margins: -(index + 1)
      color: "transparent"
      radius: shadow.card.radius + index + 1
      border.width: 1
      // Rounded to device pixels, the lines would overlap on fractional scales.
      border.pixelAligned: false
      border.color: Qt.rgba(0, 0, 0, Math.min(0.14, shadow.card.color.a * 0.3) * Math.pow(1 - index / shadow.spread, 2))
    }
  }
}
