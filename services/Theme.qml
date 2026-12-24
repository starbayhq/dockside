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
  // Text 4.5:1 and marks 3:1, as WCAG asks. The accent is also on currentFill.
  readonly property QtObject ink: QtObject {
    readonly property color text: theme.readable(Commons.Color.bar.text, theme.backdrop, 4.5)
    readonly property color accent: theme.readable(Commons.Color.accent, Colors.over(theme.currentFill, theme.backdrop), 3)
    readonly property color warning: theme.readable(Commons.Color.warning, theme.backdrop, 3)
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
  // A workspace's layout under its number. Tiling is in the number's color.
  function layoutMark(mode, color, surface) {
    return theme.svg(Art.layoutMark(mode, Art.layoutColor(mode, theme.named, surface) || theme.css(color)))
  }

  // ---- blur -------------------------------------------------------------------

  // Hyprland blurs behind the dock and its popups, above the same opacity. A
  // dock with its own space lies on the wallpaper alone, but a wide blur picks
  // up the window next to it and leaves a rim at the rounded corners: that dock
  // blurs the wallpaper only (xray).
  //
  // Omarchy turns Hyprland's blur off with its own dock hidden and a clear
  // bar. Its glass is loaded only when blur is off, so the user's own blur
  // settings stay, and it leaves blur off where the session renders on the CPU.
  readonly property bool blur: config.blur && Config.hasBackground(config)
  readonly property bool xray: blur && config.autohide === "off"
  readonly property string blurRule: blur + ":" + Colors.blurIgnoreAlpha(theme.fill.a) + ":" + xray
  onBlurRuleChanged: blurSoon.restart()
  onReadyChanged: blurSoon.restart()
  Timer { id: blurSoon; interval: 120; onTriggered: if (theme.ready) theme.applyBlur() }
  function applyBlur() {
    Hyprland.dispatch("(function() "
      + (theme.blur ? "pcall(function() if not (hl.get_config and hl.get_config(\"decoration.blur.enabled\")) then require(\"default.hypr.glass\")() end end) " : "")
      + "if _G.dockside_blur ~= \"" + theme.blurRule + "\" then "
      + "if _G.dockside_blur_rule then _G.dockside_blur_rule:set_enabled(false) end "
      + "_G.dockside_blur_rule = hl.layer_rule({ match = { namespace = \"^dockside(-overlay)?$\" }, blur = " + theme.blur
      + ", blur_popups = " + theme.blur + ", ignore_alpha = " + Colors.blurIgnoreAlpha(theme.fill.a) + " }) "
      + "if _G.dockside_xray_rule then _G.dockside_xray_rule:set_enabled(" + theme.xray + ") "
      + (theme.xray ? "else _G.dockside_xray_rule = hl.layer_rule({ match = { namespace = \"^dockside$\" }, xray = true }) " : "")
      + "end _G.dockside_blur = \"" + theme.blurRule + "\" end "
      + "return hl.dsp.no_op() end)()")
  }
  Connections {
    target: Hyprland
    // A reload drops the rules.
    function onRawEvent(event) { if (event.name === "configreloaded") blurSoon.restart() }
  }
}
