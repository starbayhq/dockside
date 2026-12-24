import QtQuick

// Dockside's mark. Copy the four drawings unchanged from
// starbay-branding/dockside/.
Image {
  id: logo

  property real size: 0
  // On the wrong background the drawing's main shape disappears.
  readonly property bool onDark: Look.background.r * 0.299 + Look.background.g * 0.587 + Look.background.b * 0.114 < 0.5

  width: size
  height: size
  sourceSize.width: Math.round(size * Screen.devicePixelRatio)
  sourceSize.height: Math.round(size * Screen.devicePixelRatio)
  source: Qt.resolvedUrl("../branding/" + (logo.size < 20 ? "small" : "logo") + (logo.onDark ? "-dark" : "") + ".svg")
}
