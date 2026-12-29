import QtQuick
import qs.Commons

// Over an edge of something that scrolls: there is more this way.
Rectangle {
  id: fade
  required property Flickable view
  required property color over
  property bool atTop: false
  property Item selection: null
  x: view.x
  y: atTop ? view.y : view.y + view.height - height
  width: view.width
  // A keyboard jump can put the selected row flush with the edge.
  // Fade the rows around it without dimming its text or check mark.
  height: {
    const full = Look.px(22)
    if (!selection) return full
    const start = selection.y - view.contentY
    return Math.max(0, Math.min(full, atTop ? start : view.height - start - selection.height))
  }
  rotation: atTop ? 180 : 0
  visible: atTop ? !view.atYBeginning : !view.atYEnd
  gradient: Gradient {
    GradientStop { position: 0; color: Util.alpha(fade.over, 0) }
    GradientStop { position: 1; color: fade.over }
  }
}
