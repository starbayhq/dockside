import QtQuick
import qs.Commons

// A key, as a cap.
Rectangle {
  id: cap

  property string key: ""
  property color ink: Look.foreground
  height: Math.round(metrics.height) + Look.px(4)
  // Single keys are square.
  width: key.length === 1 ? height : Math.round(label.implicitWidth) + Look.px(10)
  radius: Look.px(4)
  color: Util.alpha(cap.ink, 0.1)

  // As tall as the font's own line, also for a key from a fallback font.
  FontMetrics { id: metrics; font.family: Look.fontFamily; font.pixelSize: Style.font.caption }
  Text {
    id: label
    anchors.centerIn: parent
    textFormat: Text.PlainText
    // Few fonts have ↵; this one is drawn like the other glyphs.
    text: cap.key === "↵" ? "\udb80\udf11" : cap.key   // nf-md-keyboard_return
    color: cap.ink
    opacity: 0.75
    font: metrics.font
  }
}
