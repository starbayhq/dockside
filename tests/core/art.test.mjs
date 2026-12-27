import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Folders = core("Folders")
const Art = core("Art")
const Colors = core("Colors")

test("files and folders are drawn as Files draws them, in the theme's colors", () => {
  assert.equal(Folders.fileKind({ dir: false, ext: "mkv" }), "video")
  assert.equal(Folders.fileKind({ dir: false, ext: "xyz" }), "file")
  assert.equal(Folders.kindColorName("archive"), "yellow")
  const colors = Art.parseThemeColors('# c\nred = "#d12625"\nyellow = "#f1cb29"\nbad = "red"\n')
  assert.deepEqual(colors, { red: "#d12625", yellow: "#f1cb29" })
  const pal = { background: "#000", lighter: "#111", dark: "#222", foreground: "#fff", muted: "#888", accent: "#f00", colors, radius: 0, font: "monospace" }
  assert.match(Art.kindArt("file", "<&>", "x.<&>", pal), /&lt;&amp;&gt;/)
  assert.doesNotThrow(() => encodeURIComponent(Art.kindArt("file", "abc🌙", "x.abc🌙", pal)))
  const zip = Art.kindArt("archive", "zip", "a.zip", pal)
  assert.match(zip, /^<svg [^>]*viewBox="0 0 128 92"[^>]*>.*<\/svg>$/)
  assert.ok(zip.includes(">ZIP</text>") && zip.includes('fill="#f1cb29"'))
  assert.ok(Art.kindArt("file", "", "x", pal).includes('fill="#888"'))
  assert.equal(Art.placeGlyph("folder-download"), "downloads")
  assert.equal(Art.placeGlyph("folder"), "")
  assert.ok(Art.folderArt("downloads", pal).includes("<g "))
  assert.ok(!Art.folderArt("", pal).includes("<g "))
  assert.match(Art.agentSpinnerSvg("#4bb249"), /^<svg [^>]*viewBox="0 0 24 24"[^>]*><path [^>]*stroke="#4bb249"[^>]*\/><\/svg>$/)
})

test("a layout has its own mark, and tiling the number's color", () => {
  assert.match(Art.layoutMark("scrolling", "#fff"), /<circle /)
  assert.match(Art.layoutMark("floating", "#fff"), /<path d="M12 1.6L23 21.4H1Z"/)
  assert.match(Art.layoutMark(undefined, "#f00"), /<rect .*fill="#f00" stroke="#f00"/)
})

test("icon alignment accounts for transparent padding, shape and faint shadows", () => {
  function fit(width, height, alpha) {
    const data = new Uint8Array(width * height * 4)
    for (let y = 0; y < height; y++)
      for (let x = 0; x < width; x++) data[(y * width + x) * 4 + 3] = alpha(x, y)
    return Art.iconOptics(data, width, height)
  }
  const square = fit(40, 40, () => 255)
  const padded = fit(40, 40, (x, y) => x >= 2 && x < 30 && y >= 9 && y < 37 ? 255 : 24)
  const circle = fit(40, 40, (x, y) => Math.hypot(x - 19.5, y - 19.5) <= 20 ? 255 : 0)
  const wide = fit(40, 24, () => 255)
  assert.ok(Math.abs(square.scale * 40 - padded.scale * 28) < 0.001)
  assert.ok(Math.abs(padded.dx * 40 - 4 * padded.scale) < 0.001)
  assert.ok(Math.abs(padded.dy * 40 + 3 * padded.scale) < 0.001)
  assert.ok(square.scale < circle.scale && circle.scale < wide.scale)
  // Leaves the margin DockWindow.iconOffset counts on.
  assert.equal(wide.scale, 0.9)
  assert.ok(Math.abs(square.scale - 0.84) < 0.001)
  assert.equal(wide.dx, 0)
  assert.equal(wide.dy, 0)
  assert.equal(fit(40, 40, () => 0), null)
  assert.equal(fit(40, 40, (x, y) => x === y && y === 20 ? 255 : 0).scale, 1.3)
})

test("the clipping check includes faint shadows, offsets and filtering on all four sides", () => {
  const side = 72, data = new Uint8Array(side * side * 4)
  const alpha = (x, y) => (side * y + x) * 4 + 3
  const fit = { scale: 1.05, dx: 0, dy: 0 }
  data[alpha(36, 36)] = 255
  assert.ok(Art.clearIconRim(data, side, fit))
  for (const [x, y] of [[5, 37], [66, 36], [24, 5], [40, 66], [71, 71]]) {
    data[alpha(x, y)] = 1
    assert.equal(Art.clearIconRim(data, side, fit), false)
    data[alpha(x, y)] = 0
  }
  data[alpha(6, 36)] = 255
  assert.ok(Art.clearIconRim(data, side, fit))
  assert.equal(Art.clearIconRim(data, side, { ...fit, dx: -.04 }), false)
  assert.equal(Art.clearIconRim(data, side, { ...fit, dy: .04 }), false)
  assert.equal(Art.clearIconRim(data.subarray(4), side, fit), false)
})

test("layoutColor takes the layout's theme color and keeps it readable", () => {
  const colors = { blue: "#009eda", green: "#4bb249", magenta: "#0a0a0a" }
  const dark = { r: 0.2, g: 0.17, b: 0.12 }
  assert.equal(Art.layoutColor("dwindle", colors, dark), "#009eda")
  assert.equal(Art.layoutColor("scrolling", colors, dark), "#4bb249")
  // Too dark to read on the dock: lifted until it does.
  const floating = Art.layoutColor("floating", colors, dark)
  assert.notEqual(floating, "#0a0a0a")
  assert.ok(Colors.contrast(Colors.parseCss(floating), dark) >= 3)
  assert.equal(Art.layoutColor("dwindle", {}, dark), "")
})

test("svgBadge keeps extension text readable even on a darkened badge", () => {
  const pal = { background: "#1a1a1a", lighter: "#eeeeee", dark: "#222222", foreground: "#111111",
    muted: "#444444", accent: "#333333", colors: { red: "#3a1010" }, radius: 0, font: "monospace" }
  const svg = Art.kindArt("pdf", "pdf", "a.pdf", pal)
  const match = svg.match(/<text[^>]*fill="(#[0-9a-f]{6})">PDF<\/text>/)
  assert.ok(match)
  assert.ok(Colors.contrast(Colors.parseCss(match[1]), Colors.parseCss("#3a1010")) >= 4.4)
})
