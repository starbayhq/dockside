.pragma library
.import "Colors.js" as Colors
.import "Folders.js" as Folders

// Pictures drawn as SVG: folders, files and marks, in the theme's colors.

// The mark under a workspace's number, as Omarchy's bar marks a layout: a
// square tiles, a circle scrolls, a triangle floats. A solid SVG 24 units
// across; the stroke rounds the triangle's corners.
function layoutMark(mode, color) {
  var a = { fill: color, stroke: color, "stroke-width": 1.6, "stroke-linejoin": "round" }
  var shape = mode === "scrolling" ? svgEl("circle", Object.assign({ cx: 12, cy: 12, r: 10.6 }, a))
    : mode === "floating" ? svgEl("path", Object.assign({ d: "M12 1.6L23 21.4H1Z" }, a))
    : svgEl("rect", Object.assign({ x: 1.6, y: 1.6, width: 20.8, height: 20.8, rx: 4 }, a))
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"24\" height=\"24\">" + shape + "</svg>"
}

// Each layout's color from the theme's colors.toml (tiling blue, scrolling
// green, floating magenta), nudged to read 3:1 on bg as a mark; "" when the
// theme has no such color.
function layoutColor(mode, colors, bg) {
  var name = mode === "scrolling" ? "green" : mode === "floating" ? "magenta" : "blue"
  var c = Colors.parseCss((colors || {})[name])
  return c ? Colors.toCss(Colors.readable(c, bg, 3)) : ""
}

// Measure an aspect-fitted RGBA sample, ignoring faint shadows. Return
// offsets in fractions of the icon box so a stack can reuse the same fit.
function iconOptics(pixels, width, height) {
  var side = Math.max(width, height)
  var left = side, top = side, right = 0, bottom = 0
  var area = 0, sumX = 0, sumY = 0
  for (var y = 0, i = 3; y < height; y++) {
    for (var x = 0; x < width; x++, i += 4) {
      var alpha = pixels[i]
      if (alpha < 48) continue
      left = Math.min(left, x)
      top = Math.min(top, y)
      right = Math.max(right, x + 1)
      bottom = Math.max(bottom, y + 1)
      area += alpha
      sumX += (x + 0.5) * alpha
      sumY += (y + 0.5) * alpha
    }
  }
  if (!area) return null

  // A solid square looks heavier than a circle of the same width. Balance
  // the longest side with the side of a square covering the same area.
  var span = Math.max(right - left, bottom - top)
  var weight = (span + Math.sqrt(area / 255)) / 2
  var scale = Math.min(1.3, 0.84 * side / weight, 0.9 * side / span)
  function offset(mid, sum, length) {
    // Let the centre of mass nudge the outline's centre, keeping even
    // lopsided shapes inside the space reserved for the artwork.
    var nudge = Math.max(-0.04, Math.min(0.04, (mid - sum / area) * scale / (4 * side)))
    return (length / 2 - mid) * scale / side + nudge
  }
  var dx = offset((left + right) / 2, sumX, width), dy = offset((top + bottom) / 2, sumY, height)
  return { scale: scale, dx: dx, dy: dy, overflows: scale + 2 * Math.max(Math.abs(dx), Math.abs(dy)) > 1 }
}

// The optical sample deliberately ignores shadows. Only the actual square
// raster can tell us that clipping would discard nothing. Check every alpha
// in the excess plus four texels for filtering, including during cell growth.
function clearIconRim(pixels, side, fit) {
  var excess = Math.max(Math.abs(fit.dx), Math.abs(fit.dy)) + (fit.scale - 1) / 2
  var rim = Math.ceil(side * excess / fit.scale) + 4
  if (rim * 2 >= side || pixels.length !== side * side * 4) return false
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      if (x === rim && y >= rim && y < side - rim) x = side - rim
      if (pixels[4 * (side * y + x) + 3]) return false
    }
  }
  return true
}

// `key = "#hex"` lines of a theme's colors.toml.
function parseThemeColors(text) {
  var out = {}
  String(text || "").split("\n").forEach(function(line) {
    var m = line.match(/^\s*([a-z_]+)\s*=\s*"(#[0-9a-fA-F]{6})"/)
    if (m) out[m[1]] = m[2]
  })
  return out
}

// Line glyphs on a 24-unit grid; these and the art below follow Omarchy's
// Files (folio, MIT).
function glyphBox(x, y, w, h, r) {
  return "M" + (x + r) + " " + y + "H" + (x + w - r) + "Q" + (x + w) + " " + y + " " + (x + w) + " " + (y + r)
    + "V" + (y + h - r) + "Q" + (x + w) + " " + (y + h) + " " + (x + w - r) + " " + (y + h)
    + "H" + (x + r) + "Q" + x + " " + (y + h) + " " + x + " " + (y + h - r) + "V" + (y + r) + "Q" + x + " " + y + " " + (x + r) + " " + y + "Z"
}

function glyphCircle(x, y, r) {
  return "M" + (x - r) + " " + y + "a" + r + " " + r + " 0 1 0 " + 2 * r + " 0a" + r + " " + r + " 0 1 0 " + -2 * r + " 0"
}

var GLYPH_PAGE = "M8 3H14L18 7V19Q18 21 16 21H8Q6 21 6 19V5Q6 3 8 3ZM14 3v4h4"

function glyphPath(name) {
  switch (name) {
  case "documents": return GLYPH_PAGE + "M9 12h6M9 16h6"
  case "downloads": return "M12 4v11M7 10l5 5 5-5M4 20h16"
  case "pictures": return glyphBox(3, 5, 18, 14, 2) + "M3 16l5-5 4 4 3-3 6 6" + glyphCircle(16, 9, 1.5)
  case "music": return "M9 17V5l11-2v12" + glyphCircle(6.5, 17, 2.5) + glyphCircle(17.5, 15, 2.5)
  case "videos": return glyphBox(3, 5, 18, 14, 2) + "M10 9v6l5-3z"
  case "archive": return glyphBox(3, 4, 18, 16, 2) + "M3 9h18M12 9v8M9.5 12h2.5M12 15h2.5"
  case "spreadsheet": return glyphBox(3, 4, 18, 16, 2) + "M3 9.5h18M3 14.5h18M9 9.5v10.5M15 9.5v10.5"
  case "presentation": return glyphBox(3, 4, 18, 12, 2) + "M12 16v3M8 21l4-2 4 2M7.5 13v-2M12 13v-5M16.5 13v-3.5"
  case "font": return "M5.5 20L12 4l6.5 16M7.5 15h9M4 20h3.5M16.5 20h3.5"
  case "database": return "M4.5 6.5a7.5 2.5 0 1 0 15 0a7.5 2.5 0 1 0 -15 0M4.5 6.5v11M19.5 6.5v11M4.5 12a7.5 2.5 0 0 0 15 0M4.5 17.5a7.5 2.5 0 0 0 15 0"
  case "package": return "M12 3l8 4.5v9L12 21l-8-4.5v-9zM12 12l8-4.5M12 12v9M12 12L4 7.5"
  case "executable": return glyphBox(3, 4, 18, 16, 2) + "M7 10l3 2.5L7 15M12 15h5"
  case "play": return "M8 5v14l11-7z"
  default: return GLYPH_PAGE
  }
}

// SVG pieces; colors are "#rrggbb" or "rgb(…)", opacity separate.
function svgAttrs(a) {
  var out = ""
  for (var k in a) out += " " + k + "=\"" + a[k] + "\""
  return out
}

function svgEl(tag, a) { return "<" + tag + svgAttrs(a) + "/>" }

// A glyph `size` units across, centered on (cx, cy).
function svgGlyph(name, cx, cy, size, color, stroke) {
  var k = size / 24
  return "<g transform=\"translate(" + (cx - size / 2) + " " + (cy - size / 2) + ") scale(" + k + ")\">"
    + svgEl("path", { d: glyphPath(name), fill: "none", stroke: color, "stroke-width": stroke / k,
      "stroke-linecap": "round", "stroke-linejoin": "round" }) + "</g>"
}

// The extension on a strip of the kind's color, its left edge or centre at x.
function svgBadge(ext, x, bottom, pal, color, centered) {
  // An extension can contain XML delimiters, line breaks or a surrogate pair.
  var text = String(ext || "").toUpperCase().slice(0, 4).replace(/[\ud800-\udbff]$/, "").replace(/[\x00-\x1f]/g, " ")
  if (!text) return ""
  var w = text.length * 5.6 + 8, h = 12
  var left = centered ? x - w / 2 : x
  text = text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
  var bg = Colors.parseCss(color)
  var fg = Colors.parseCss(pal.background)
  var ink = bg && fg ? Colors.toCss(Colors.readable(fg, bg, 4.5)) : pal.background
  return svgEl("rect", { x: left, y: bottom - h, width: w, height: h, fill: color })
    + "<text x=\"" + (left + w / 2) + "\" y=\"" + (bottom - 3) + "\" text-anchor=\"middle\" font-family=\"" + pal.font
    + "\" font-size=\"9\" font-weight=\"bold\" fill=\"" + ink + "\">" + text + "</text>"
}

function svgArt(body) {
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 128 92\" width=\"128\" height=\"92\">" + body + "</svg>"
}

// A folder: a card with a tab on its top left edge, corners rounded by r.
function folderPath(r) {
  if (r <= 0) return "M4.5 88.5V0.5H46L50 6.5H123.5V88.5Z"
  var t = Math.min(r, 3)
  return "M4.5 " + (88.5 - r) + "V" + (0.5 + r) + "Q4.5 0.5 " + (4.5 + r) + " 0.5"
    + "H" + (46 - t) + "Q46 0.5 " + (46 + t * 0.6) + " " + (0.5 + t * 0.9) + "L" + (50 - t * 0.6) + " " + (6.5 - t * 0.9)
    + "Q50 6.5 " + (50 + t) + " 6.5H" + (123.5 - r) + "Q123.5 6.5 123.5 " + (6.5 + r)
    + "V" + (88.5 - r) + "Q123.5 88.5 " + (123.5 - r) + " 88.5H" + (4.5 + r) + "Q4.5 88.5 4.5 " + (88.5 - r) + "Z"
}

// Keep the Files card in popups. On the dock use a paper insert, a tab,
// a hard shadow and a large contrasting place mark on the front flap.
function folderArt(place, pal, solid) {
  if (!solid) return svgArt(svgEl("path", { d: folderPath(pal.radius), fill: pal.lighter })
    + (place ? svgGlyph(place, 64, 47.5, 36, pal.accent, 2.6) : ""))
  var back = "M8 10Q8 3 15 3H47Q51 3 54 7L59 13H113Q120 13 120 20V80Q120 86 113 86H15Q8 86 8 80Z"
  return svgArt(svgEl("path", { d: back, fill: pal.shadow, transform: "translate(0 4)" })
    + svgEl("path", { d: back, fill: pal.mark, stroke: pal.edge, "stroke-width": 2.5 })
    + svgEl("rect", { x: 18, y: 21, width: 92, height: 45, rx: 4, fill: pal.paper })
    + svgEl("rect", { x: 8, y: 31, width: 112, height: 55, rx: 7, fill: pal.accent, stroke: pal.edge, "stroke-width": 2.5 })
    + (place ? svgGlyph(place, 64, 58, 46, pal.background, 5)
      : svgEl("rect", { x: 18, y: 71, width: 30, height: 5, rx: 2, fill: pal.background, opacity: 0.45 })))
}

// A stand-in for a file with no thumbnail, on 128×92: a page with text
// lines, a card with its kind's glyph, a disc, a waveform or a reel, as
// Files draws them, with its extension on a badge.
function kindArt(kind, ext, name, pal) {
  if (kind === "folder") return folderArt("", pal)
  var color = (pal.colors || {})[Folders.kindColorName(kind)] || pal.muted
  var r = pal.radius
  var edge = { fill: pal.lighter, stroke: pal.foreground, "stroke-opacity": ".16", "stroke-width": 1, rx: r }
  if (kind === "audio") {
    var bars = ""
    for (var i = 0; i < 18; i++) {
      var h = 0
      for (var j = 0; j < name.length; j++) h = (h * 31 + name.charCodeAt(j) + i * 7) % 997
      var bh = 10 + h % 40
      bars += svgEl("rect", { x: 11.5 + i * 6, y: 46 - bh / 2, width: 3, height: bh, fill: color })
    }
    return svgArt(svgEl("rect", { width: 128, height: 92, fill: pal.lighter, rx: r }) + bars)
  }
  if (kind === "video")
    return svgArt(svgEl("rect", { width: 128, height: 92, fill: pal.dark, rx: r }) + svgGlyph("play", 64, 46, 22, color, 1.6))
  if (kind === "disc")
    return svgArt(svgEl("circle", { cx: 64, cy: 46, r: 44, fill: pal.lighter, stroke: color, "stroke-opacity": ".55", "stroke-width": 1.5 })
      + "<g transform=\"translate(20 2)\">" + svgEl("path", { d: "M17.1 41.6A27 27 0 0 1 32.6 19.5M70.6 39.3A27 27 0 0 1 63.1 63.1",
        fill: "none", stroke: color, "stroke-opacity": ".45", "stroke-width": 2, "stroke-linecap": "round" }) + "</g>"
      + svgEl("circle", { cx: 64, cy: 46, r: 16, fill: "none", stroke: color, "stroke-opacity": ".45", "stroke-width": 1 })
      + svgEl("circle", { cx: 64, cy: 46, r: 8, fill: pal.background, stroke: pal.foreground, "stroke-opacity": ".22", "stroke-width": 1.5 })
      + svgBadge(ext, 64, 83, pal, color, true))
  var symbol = { archive: "archive", spreadsheet: "spreadsheet", presentation: "presentation", font: "font",
    database: "database", package: "package", executable: "executable" }[kind]
  if (symbol)
    return svgArt(svgEl("rect", Object.assign({ x: 22.5, y: 0.5, width: 83, height: 91 }, edge))
      + svgGlyph(symbol, 64, ext ? 38 : 46, 40, color, 2.3) + svgBadge(ext, 22, 86, pal, color))
  var lines = [[21, 48], [29, 48], [37, 40], [45, 48], [53, 30]].map(function(l) {
    return svgEl("rect", { x: 40, y: l[0], width: l[1], height: 2, fill: pal.foreground, "fill-opacity": ".3" })
  }).join("")
  return svgArt(svgEl("rect", Object.assign({ x: 31.5, y: 0.5, width: 65, height: 91 }, edge))
    + svgEl("rect", { x: 40, y: 11, width: 34, height: 4, fill: color }) + lines + svgBadge(ext, 31, 86, pal, color))
}

var PLACE_GLYPHS = { "folder-download": "downloads", "folder-documents": "documents", "folder-pictures": "pictures",
  "folder-music": "music", "folder-videos": "videos" }

function placeGlyph(icon) {
  return PLACE_GLYPHS[icon] || ""
}

// A 135-degree spinner arc on 24x24, replacing a per-badge Canvas buffer.
function agentSpinnerSvg(color) {
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"24\" height=\"24\">"
    + "<path d=\"M12 2.4A9.6 9.6 0 0 1 18.79 18.79\" fill=\"none\" stroke=\"" + color
    + "\" stroke-width=\"3.2\" stroke-linecap=\"round\"/></svg>"
}
