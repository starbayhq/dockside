import QtQuick
import qs.Commons

// The bar at the bottom of a card: where you are on the left, what you can do on
// the right, as in Hatchway.
Rectangle {
  id: footer

  property string title: ""
  property bool logo: false
  // The buttons.
  default property alias buttons: buttons.data

  height: Look.px(42)
  color: Util.alpha(Look.foreground, 0.04)
  bottomLeftRadius: Style.cornerRadius
  bottomRightRadius: Style.cornerRadius

  Rectangle { width: parent.width; height: Style.spacing.hairline; color: Look.line }

  Logo {
    id: mark
    x: Look.px(16)
    anchors.verticalCenter: parent.verticalCenter
    visible: footer.logo
    // The small drawing blurs below 16 px.
    size: Math.max(16, Look.px(16))
  }
  Label {
    x: footer.logo ? mark.x + mark.width + Look.px(8) : mark.x
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(0, buttons.x - x - Look.px(8))
    size: Style.font.bodySmall
    text: footer.title
    opacity: 0.6
    elide: Text.ElideRight
  }
  Row {
    id: buttons
    anchors.right: parent.right
    anchors.rightMargin: Look.px(8)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Look.px(2)
  }
}
