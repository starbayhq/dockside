import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "../core/Art.js" as Art
import "../core/Colors.js" as Colors
import "../core/Config.js" as Config

// The dock's colors. It is see-through, so its text and accents are read
// against its fill laid over the wallpaper under it, and nudged lighter or
// darker where one of the theme's own would not read there.
Item {
  id: theme

  required property var config
  property bool ready: false
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy/current"

  function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a === undefined ? c.a : a) }
  function css(c) {
    return "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")"
  }
  function readable(c, bg, ratio) { return theme.rgba(Colors.readable(c, bg, ratio), c.a) }

  // ---- the dock itself ------------------------------------------------------

  readonly property color fill: {
    var c = theme.config
    var base = c.background === "bar" ? Commons.Color.bar.background
      : c.background === "black" ? Qt.rgba(0, 0, 0, 1)
      : c.background === "accent" ? Qt.tint(Commons.Color.popups.background, Util.alpha(Commons.Color.accent, 0.22))
      : c.background === "none" ? Qt.rgba(0, 0, 0, 0)
      : Commons.Color.popups.background
    return Qt.rgba(base.r, base.g, base.b, base.a * c.opacity / 100)
  }
  readonly property var backdrop: Colors.over(theme.fill, theme.wallpaperTone)
  readonly property color borderColor: theme.rgba(Colors.dockBorder(theme.fill, theme.wallpaperTone))
  readonly property color dividerColor: theme.rgba(Colors.dockDivider(theme.backdrop))
  // Without a dock card, give just the current workspace a tinted surface.
  // Its label and running marks sit on that surface, not on the wallpaper.
  readonly property color workspaceFill: theme.rgba(Colors.workspacePill(Util.alpha(Qt.tint(Commons.Color.popups.background,
    Util.alpha(Commons.Color.accent, 0.09)), 0.54), theme.backdrop))
  readonly property QtObject workspaceInk: QtObject {
    readonly property var surface: Colors.over(theme.workspaceFill, theme.backdrop)
    readonly property color text: theme.readable(Commons.Color.foreground, surface, 4.5)
    readonly property color accent: theme.readable(Commons.Color.accent, surface, 4.5)
    readonly property color warning: theme.readable(Commons.Color.warning, surface, 4.5)
  }
  // Behind the current workspace: a step off the dock, as a selected row is off
  // its menu.
  readonly property color currentFill: Util.alpha(theme.ink.text, 0.12)
  // Each of them colors a number somewhere, so all have the 4.5:1 that WCAG asks
  // of text. The accent and the warning are also on currentFill.
  readonly property QtObject ink: QtObject {
    readonly property var current: Colors.over(theme.currentFill, theme.backdrop)
    readonly property color text: theme.readable(Commons.Color.bar.text, theme.backdrop, 4.5)
    readonly property color accent: theme.readable(Commons.Color.accent, current, 4.5)
    readonly property color warning: theme.readable(Commons.Color.warning, current, 4.5)
  }

  // ---- the wallpaper ----------------------------------------------------------

  // The theme's background until a dock window has sampled the wallpaper
  // (ui/Pixels.qml), and for one that is a video.
  property color wallpaperTone: Commons.Color.background
  property int revision: 0
  readonly property string wallpaper: "file://" + stateDir.split("/").map(encodeURIComponent).join("/") + "/background?v=" + revision
  function sampled(url, tone) {
    if (url === theme.wallpaper) theme.wallpaperTone = tone ? theme.rgba(tone, 1) : Commons.Color.background
  }

  // The links to the wallpaper and the theme are replaced in here.
  DirectoryWatch {
    path: theme.stateDir
    onChanged: { theme.revision++; colorsFile.reload() }
  }
  // Drop the previous theme's wallpaper at once, or a switch from light to dark
  // would show dark text on a dark dock until the new one is sampled.
  Connections {
    target: Commons.Color
    function onBackgroundChanged() {
      theme.wallpaperTone = Commons.Color.background
      theme.revision++
      colorsFile.reload()
    }
  }

  // ---- drawings ---------------------------------------------------------------

  // The theme's own named colors.
  property var named: ({})
  FileView {
    id: colorsFile
    path: theme.stateDir + "/theme/colors.toml"
    printErrors: false
    onLoaded: theme.named = Art.parseThemeColors(text())
    onLoadFailed: theme.named = ({})
  }

  function svg(text) { return "data:image/svg+xml;utf8," + encodeURIComponent(text) }
  // Read the number's changing color only for themes missing this layout's
  // own color. Otherwise its SVG stays the same as focus moves.
  function layoutMark(mode, label, surface) {
    return theme.svg(Art.layoutMark(mode, Art.layoutColor(mode, theme.named, surface) || theme.css(label.color)))
  }

  // ---- blur -------------------------------------------------------------------

  // Hyprland blurs behind the dock and its popups, above the same opacity
  // (scripts/blur.lua). A dock with its own space lies on the wallpaper alone,
  // but a wide blur picks up the window next to it and leaves a rim at the
  // rounded corners: that dock blurs the wallpaper only (xray).
  readonly property bool blur: config.blur && Config.hasBackground(config)
  readonly property bool xray: blur && config.autohide === "off"
  readonly property string blurLook: [blur, Colors.blurIgnoreAlpha(theme.fill.a), xray].join(", ")
  onBlurLookChanged: blurSoon.restart()
  onReadyChanged: blurSoon.restart()
  Timer { id: blurSoon; interval: 120; onTriggered: if (theme.ready) theme.applyBlur() }
  function applyBlur() {
    var file = decodeURIComponent(Qt.resolvedUrl("../scripts/blur.lua").toString().replace(/^file:\/\//, ""))
    Hyprland.dispatch("assert(loadfile(" + JSON.stringify(file) + "))(" + theme.blurLook + ", " + theme.instance + ")")
  }
  readonly property int instance: Math.floor(Math.random() * 1e9)
  Component.onDestruction: Hyprland.dispatch("(function() if dockside_blur then dockside_blur.leave("
    + theme.instance + ") end return hl.dsp.no_op() end)()")
  Connections {
    target: Hyprland
    // A reload drops the rules.
    function onRawEvent(event) { if (event.name === "configreloaded") blurSoon.restart() }
  }
}
