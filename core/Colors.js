.pragma library

// Contrast: colors that stay readable on whatever is behind the dock.

// WCAG 2 relative luminance and contrast ratio (1..21).
function luminance(c) {
  function channel(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
}

function contrastFromLum(x, y) {
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}

function contrast(a, b) {
  return contrastFromLum(luminance(a), luminance(b))
}

function mix(a, b, t) {
  return { r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t }
}

// What shows for a see-through fill laid over the color under it.
function over(fill, under) {
  return mix(under, fill, fill.a === undefined ? 1 : fill.a)
}

// The color itself when it reads on bg at the ratio given, else the least
// step of it toward white or black (whichever bg leaves more room for) that
// does, so a theme's hue survives wherever it can.
function readable(fg, bg, ratio) {
  var lb = luminance(bg)
  if (contrastFromLum(luminance(fg), lb) >= ratio) return fg
  var to = contrastFromLum(1, lb) >= contrastFromLum(0, lb)
    ? { r: 1, g: 1, b: 1 } : { r: 0, g: 0, b: 0 }
  var lo = 0, hi = 1
  for (var i = 0; i < 16; i++) {
    var t = (lo + hi) / 2
    if (contrastFromLum(luminance(mix(fg, to, t)), lb) >= ratio) hi = t
    else lo = t
  }
  return mix(fg, to, hi)
}

// "#rrggbb" or "rgb(r,g,b)" (0..255) to a color, and back to "#rrggbb".
function parseCss(s) {
  s = String(s || "")
  var m = s.match(/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i)
  if (m) return { r: parseInt(m[1], 16) / 255, g: parseInt(m[2], 16) / 255, b: parseInt(m[3], 16) / 255 }
  m = s.match(/^rgb\((\d+),\s*(\d+),\s*(\d+)\)$/)
  return m ? { r: m[1] / 255, g: m[2] / 255, b: m[3] / 255 } : null
}

function toCss(c) {
  return "#" + [c.r, c.g, c.b].map(function(v) {
    var h = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)
    return h.length < 2 ? "0" + h : h
  }).join("")
}

function fitCss(css, bg, ratio) {
  var c = parseCss(css)
  return c ? toCss(readable(c, bg, ratio)) : css
}

// The icon palette (folderArt, kindArt) fitted to the surface it lies on:
// the paper (lighter, dark) stands off it at 2:1, so a folder or a card
// keeps its shape, and the accent and kind colors drawn on the paper read
// there at 3:1.
function fitPalette(pal, surface) {
  var out = Object.assign({}, pal)
  out.lighter = fitCss(pal.lighter, surface, 2)
  out.dark = fitCss(pal.dark, surface, 2)
  var paper = parseCss(out.lighter) || surface
  out.accent = fitCss(pal.accent, paper, 3)
  out.muted = fitCss(pal.muted, paper, 3)
  out.colors = {}
  for (var k in pal.colors || {}) out.colors[k] = fitCss(pal.colors[k], paper, 3)
  return out
}

// A folder's own icon on the dock. Its face keeps the theme's accent whatever
// the wallpaper is: where that blends in, the outline changes instead.
function dockIconPalette(pal, surface) {
  var face = parseCss(pal.accent)
  return {
    accent: toCss(face),
    background: fitCss(pal.background, face, 4.5),
    shadow: pal.dark,
    edge: contrast(face, surface) < 2 ? fitCss(pal.dark, surface, 3) : "none",
    paper: pal.foreground,
    mark: pal.muted
  }
}

// The wallpaper's average color under the dock: the outer tenth of the screen
// at its edge, along the middle half. pixels ({ data, width, height }, RGBA) is
// a small copy of the picture, which is scaled to cover the screen.
function stripTone(pixels, screenWidth, screenHeight, edge) {
  var w = pixels.width, h = pixels.height
  var scale = Math.max(screenWidth / w, screenHeight / h)
  var seenW = screenWidth / scale, seenH = screenHeight / scale
  var side = edge === "left" || edge === "right"
  var from = edge === "top" || edge === "left" ? 0 : 0.9
  var area = side ? { x: from, y: 0.25, w: 0.1, h: 0.5 } : { x: 0.25, y: from, w: 0.5, h: 0.1 }
  function span(start, size, seen, max) {
    var first = Math.max(0, Math.min(max - 1, Math.floor((max - seen) / 2 + start * seen)))
    return [first, Math.max(first + 1, Math.min(max, Math.ceil((max - seen) / 2 + (start + size) * seen)))]
  }
  var xs = span(area.x, area.w, seenW, w), ys = span(area.y, area.h, seenH, h)
  var r = 0, g = 0, b = 0, n = 0
  for (var y = ys[0]; y < ys[1]; y++) {
    for (var x = xs[0]; x < xs[1]; x++, n++) {
      var i = (y * w + x) * 4
      r += pixels.data[i]
      g += pixels.data[i + 1]
      b += pixels.data[i + 2]
    }
  }
  return { r: r / n / 255, g: g / n / 255, b: b / n / 255 }
}

// Hyprland's ignore_alpha threshold for the dock's blur rule: high enough
// that anti-aliased rounded-corner pixels (including faint shadow strokes)
// stay below the cutoff instead of catching a dark blur rim, yet safely
// below the dock fill's own quantized alpha and translucent popups.
function blurIgnoreAlpha(fillAlpha) {
  var a = typeof fillAlpha === "number" && isFinite(fillAlpha) ? fillAlpha : 0
  if (a <= 0) return 0.05
  var cutoff = Math.min(a * 0.88, a - 0.02)
  return Math.round(Math.max(0.01, Math.min(0.65, cutoff)) * 100) / 100
}

// Tonal stroke for a surface: deepens light surfaces in their own hue and
// lifts dark ones toward white, keeping warm themes warm and cool ones cool.
function surfaceStroke(surface) {
  function clamp01(v) { return typeof v === "number" && isFinite(v) ? Math.max(0, Math.min(1, v)) : 0 }
  function shade(v) { return Math.pow(clamp01(v), 2.4) * 0.35 }
  var s = { r: clamp01(surface && surface.r), g: clamp01(surface && surface.g), b: clamp01(surface && surface.b) }
  var lum = luminance(s)
  var light = contrastFromLum(0, lum) > contrastFromLum(1, lum)
  return {
    surface: s,
    lum: lum,
    light: light,
    color: light ? { r: shade(s.r), g: shade(s.g), b: shade(s.b) } : mix(s, { r: 1, g: 1, b: 1 }, 0.85)
  }
}

// Tonal border fitted to the dock's active surface (fill over wallpaper):
// deepens light surfaces in their own hue and lifts dark ones toward white
// until the rendered stroke stands off both the card and the wallpaper at a
// subtle contrast. Composited over fill so Qt's non-overlapping border strip
// stays opaque on opaque docks and matches glass opacity on translucent ones.
function dockBorder(fill, wallpaper) {
  function clamp01(v) { return typeof v === "number" && isFinite(v) ? Math.max(0, Math.min(1, v)) : 0 }
  var f = fill || { r: 0, g: 0, b: 0, a: 0 }
  var fr = clamp01(f.r), fg = clamp01(f.g), fb = clamp01(f.b)
  var fa = typeof f.a === "number" && isFinite(f.a) ? clamp01(f.a) : 1
  var w = wallpaper ? { r: clamp01(wallpaper.r), g: clamp01(wallpaper.g), b: clamp01(wallpaper.b) }
    : { r: fr, g: fg, b: fb }
  var tone = surfaceStroke(over({ r: fr, g: fg, b: fb, a: fa }, w))
  var surface = tone.surface, lumSurf = tone.lum, lumWall = luminance(w), light = tone.light, stroke = tone.color
  var targetSurf = fa === 0 ? 1.6 : light ? 1.38 : 1.45
  var targetWall = fa === 0 ? 1.6 : 1.28
  var sa = 0.34, best = -1
  for (var i = 12; i <= 34; i++) {
    var t = i / 100
    var lSeen = luminance(mix(surface, stroke, t))
    var cs = contrastFromLum(lSeen, lumSurf)
    var cw = contrastFromLum(lSeen, lumWall)
    if (cs >= targetSurf && cw >= targetWall) { sa = t; break }
    var score = Math.min(cs / targetSurf, cw / targetWall)
    if (score > best) { best = score; sa = t }
  }
  var a = sa + fa * (1 - sa)
  return {
    r: a > 0 ? (sa * stroke.r + fa * (1 - sa) * fr) / a : stroke.r,
    g: a > 0 ? (sa * stroke.g + fa * (1 - sa) * fg) / a : stroke.g,
    b: a > 0 ? (sa * stroke.b + fa * (1 - sa) * fb) / a : stroke.b,
    a: a
  }
}

// Tonal divider drawn over a dock surface (card backdrop or workspace pill):
// shares dockBorder's hue at a slightly gentler contrast so crisp rounded-pixel
// dividers match the visual weight of the outer border without overpowering it.
function dockDivider(surface) {
  var tone = surfaceStroke(surface)
  var s = tone.surface, lumSurf = tone.lum, stroke = tone.color
  var target = tone.light ? 1.28 : 1.35
  var sa = 0.34
  for (var i = 10; i <= 34; i++) {
    var t = i / 100
    if (contrastFromLum(luminance(mix(s, stroke, t)), lumSurf) >= target) {
      sa = t
      break
    }
  }
  return { r: stroke.r, g: stroke.g, b: stroke.b, a: sa }
}

// The current workspace's fill when no dock card lies under it: kept as it is
// where it stands off the wallpaper, else shifted toward the wallpaper's own
// tonal stroke by the least step that does.
function workspacePill(fill, wallpaper) {
  var stroke = surfaceStroke(wallpaper).color
  var c = fill
  for (var i = 0; i <= 50; i++) {
    c = mix(fill, stroke, i / 50)
    c.a = fill.a
    if (contrast(over(c, wallpaper), wallpaper) >= 1.25) break
  }
  return c
}

// Snap a 1 px logical divider to an exact device-pixel column centered on its
// slot so fractional scales never draw neighboring dividers at uneven widths.
function hairline(globalX, scale) {
  var s = typeof scale === "number" && isFinite(scale) && scale > 0 ? scale : 1
  var x = typeof globalX === "number" && isFinite(globalX) ? globalX : 0
  var phys = Math.max(1, Math.round(s))
  var width = phys / s
  var snapped = Math.round((x + (1 - width) / 2) * s) / s
  return { offset: snapped - x, width: width }
}
