import QtQuick
import qs.Commons

// Over an edge of something that scrolls: there is more this way.
Rectangle {
  id: fade
  required property Flickable view
  required property color over
  property bool atTop: false
  x: view.x
  y: atTop ? view.y : view.y + view.height - height
  width: view.width
  height: Look.px(22)
  rotation: atTop ? 180 : 0
  visible: atTop ? !view.atYBeginning : !view.atYEnd
  gradient: Gradient {
    GradientStop { position: 0; color: Util.alpha(fade.over, 0) }
    GradientStop { position: 1; color: fade.over }
  }
}
