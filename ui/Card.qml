import QtQuick
import qs.Commons
import qs.Ui

// The surface of a menu, a popup or the settings: the theme's menu, with its
// border and corners.
BorderSurface {
  radius: Style.cornerRadius
  color: Look.background
  borderSpec: Look.borderSpec
}
