import QtQuick
import qs.Commons

// Around the part of a card that has the keyboard.
Rectangle {
  property bool shown: parent.activeFocus
  anchors.fill: parent
  anchors.margins: -Look.px(3)
  radius: parent.radius > 0 ? parent.radius + Look.px(3) : 0
  visible: shown
  color: "transparent"
  border.width: Math.max(1, Look.px(2))
  border.color: Look.accent
}
