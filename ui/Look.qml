pragma Singleton
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../core/Colors.js" as Colors

// What the menus, popups and settings are drawn with: the colors, border and
// font of the theme's menu, at Omarchy's own sizes. Hatchway takes the same ones,
// so Deck's parts match each other.
QtObject {
  id: look

  function px(v) { return Style.space(v) }

  // The overlay reserves enough space before the menu's rows are built.
  readonly property int menuMaxWidth: px(400)
  readonly property int menuRowHeight: px(34)
  readonly property int menuMargin: px(6)
  readonly property string fontFamily: Style.font.menuFamily
  readonly property color background: Commons.Color.menu.background
  readonly property color opaque: Util.alpha(look.background, 1)
  readonly property color foreground: Commons.Color.menu.text
  // Lines within a card, and the edge of something small on its own.
  readonly property color line: Util.alpha(look.foreground, 0.12)
  readonly property color edge: Util.alpha(look.foreground, 0.18)
  readonly property var borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))

  // A theme's selected row can be the other way round from the rest of the menu,
  // light where that is dark. So text on it, and the accent off it, are only
  // used where they can be read (WCAG: 4.5 for text, 3 for marks).
  readonly property color selectedBackground: Commons.Color.menu.selectedBackground
  readonly property color selectedForeground: look.first([look.foreground, Commons.Color.menu.selectedText], look.selectedBackground, 4.5)
  readonly property color accent: look.first(look.accents, look.background, 3)
  readonly property color selectedAccent: look.first(look.accents, look.selectedBackground, 3)
  readonly property var accents: [Commons.Color.menu.selectedText, Commons.Color.accent, look.foreground]

  // The first color that reaches the contrast on the fill, or else the best.
  function first(colors, fill, ratio) {
    var under = Colors.over(fill, look.opaque), best = colors[0], most = 0
    for (var i = 0; i < colors.length; i++) {
      var c = Colors.contrast(Colors.over(colors[i], under), under)
      if (c >= ratio) return colors[i]
      if (c > most) { most = c; best = colors[i] }
    }
    return best
  }
}
