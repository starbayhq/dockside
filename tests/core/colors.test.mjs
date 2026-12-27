import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Art = core("Art")
const Colors = core("Colors")

test("readable keeps a color that reads and nudges one that does not", () => {
  const rgb = hex => ({ r: parseInt(hex.slice(1, 3), 16) / 255, g: parseInt(hex.slice(3, 5), 16) / 255, b: parseInt(hex.slice(5, 7), 16) / 255 })
  const white = { r: 1, g: 1, b: 1 }, black = { r: 0, g: 0, b: 0 }
  assert.equal(Math.round(Colors.contrast(white, black)), 21)
  // Already readable: unchanged.
  const beige = rgb("#d3ccb9"), keycap = rgb("#312b20")
  assert.deepEqual(Colors.readable(beige, keycap, 4.5), beige)
  // A yellow accent on a pale ground goes darker, just enough.
  const yellow = rgb("#f1cb29"), pale = rgb("#f0ead6")
  const dark = Colors.readable(yellow, pale, 3)
  assert.ok(Colors.contrast(dark, pale) >= 3 && Colors.contrast(dark, pale) < 3.1)
  assert.ok(dark.r < yellow.r && dark.r > dark.b, "keeps its hue")
  // On a dark ground the same nudge goes lighter.
  const gray = rgb("#444444")
  assert.ok(Colors.readable(gray, keycap, 4.5).r > gray.r)
  // A see-through fill shows what is under it.
  assert.deepEqual(Colors.over({ r: 1, g: 0, b: 0, a: 0.25 }, black), { r: 0.25, g: 0, b: 0 })
  assert.deepEqual(Colors.over({ r: 1, g: 0, b: 0 }, black), { r: 1, g: 0, b: 0 })
})

test("dockBorder adapts its tone to light, dark, opaque and bare docks", () => {
  const warmWall = Colors.parseCss("#f7dec0"), darkWall = Colors.parseCss("#11111b")
  const cream = { ...Colors.parseCss("#fffaf0"), a: 0.36 }
  const warmBorder = Colors.dockBorder(cream, warmWall)
  const warmSeen = Colors.over(warmBorder, warmWall)
  const warmSurface = Colors.over(cream, warmWall)
  assert.ok(warmSeen.r > warmSeen.b, "keeps the warm cream hue instead of turning gray")
  assert.ok(Colors.contrast(warmSeen, warmSurface) >= 1.35 && Colors.contrast(warmSeen, warmSurface) < 1.7)
  assert.ok(Colors.contrast(warmSeen, warmWall) >= 1.25)
  assert.ok(warmBorder.a > cream.a && warmBorder.a < 0.65)

  // An opaque dock gets an opaque border so the desktop never bleeds through.
  const opaqueWarm = Colors.dockBorder({ ...Colors.parseCss("#fffaf0"), a: 1 }, warmWall)
  assert.equal(opaqueWarm.a, 1)
  assert.ok(Colors.contrast(opaqueWarm, warmWall) >= 1.25)

  // Dark and black docks lift toward white so the border stays visible.
  const darkFill = { ...Colors.parseCss("#1e1e2e"), a: 0.45 }
  const darkBorder = Colors.dockBorder(darkFill, darkWall)
  const darkSeen = Colors.over(darkBorder, darkWall)
  const darkSurface = Colors.over(darkFill, darkWall)
  assert.ok(darkSeen.r > darkSurface.r && darkSeen.b > darkSeen.r)
  assert.ok(Colors.contrast(darkSeen, darkSurface) >= 1.4 && Colors.contrast(darkSeen, darkWall) >= 1.25)

  const blackOpaque = Colors.dockBorder({ r: 0, g: 0, b: 0, a: 1 }, darkWall)
  assert.equal(blackOpaque.a, 1)
  assert.ok(blackOpaque.r > 0.12 && blackOpaque.r < 0.3)

  // A bare dock frames directly against the wallpaper.
  const bareLight = Colors.dockBorder({ r: 0, g: 0, b: 0, a: 0 }, warmWall)
  assert.ok(bareLight.a > 0.1 && bareLight.a < 0.4)
  assert.ok(Colors.contrast(Colors.over(bareLight, warmWall), warmWall) >= 1.5)

  // Section dividers share the same tonal hue as the border at a gentler contrast.
  const warmDiv = Colors.dockDivider(warmSurface)
  const warmDivSeen = Colors.over(warmDiv, warmSurface)
  assert.ok(warmDivSeen.r > warmDivSeen.b)
  assert.ok(Colors.contrast(warmDivSeen, warmSurface) >= 1.25 && Colors.contrast(warmDivSeen, warmSurface) < 1.4)
  const darkDiv = Colors.dockDivider(darkSurface)
  const darkDivSeen = Colors.over(darkDiv, darkSurface)
  assert.ok(darkDivSeen.r > darkSurface.r)
  assert.ok(Colors.contrast(darkDivSeen, darkSurface) >= 1.32 && Colors.contrast(darkDivSeen, darkSurface) < 1.5)
})

test("fitPalette lifts the paper off its surface and the colors off the paper", () => {
  const surface = Colors.parseCss("#312b20")
  const pal = { background: "#312b20", lighter: "#494335", dark: "#251d0e", accent: "rgb(73,67,53)", muted: "#948d73",
    colors: { yellow: "#f1cb29", blue: "#3a3a4a" }, radius: 4 }
  const out = Colors.fitPalette(pal, surface)
  const paper = Colors.parseCss(out.lighter)
  // Within what rounding to 8-bit channels takes off.
  const near = (c, bg, ratio) => Colors.contrast(Colors.parseCss(c), bg) > ratio - 0.05 && Colors.contrast(Colors.parseCss(c), bg) < ratio + 0.05
  assert.ok(near(out.lighter, surface, 2))
  assert.ok(near(out.dark, surface, 2))
  assert.ok(near(out.accent, paper, 3))
  assert.ok(near(out.colors.blue, paper, 3))
  assert.equal(out.colors.yellow, "#f1cb29", "a color that reads is left alone")
  assert.equal(out.background, pal.background)
  assert.equal(pal.lighter, "#494335", "the palette given is not touched")
})

test("hairline snaps 1 px dividers to identical device-pixel widths at fractional scales", () => {
  for (const scale of [1, 1.25, 1.5, 1.75, 2, 2.5]) {
    const expectedPhys = Math.max(1, Math.round(scale))
    const width = Colors.hairlineWidth(scale)
    for (let x = 100; x < 112; x += .125) {
      const offset = Colors.hairlineOffset(x, scale, width)
      const physStart = (x + offset) * scale
      const physWidth = width * scale
      assert.ok(Math.abs(offset - (1 - width) / 2) <= .5 / scale + 1e-6)
      assert.ok(Math.abs(physStart - Math.round(physStart)) < 1e-6, `start ${physStart} at x=${x} s=${scale}`)
      assert.ok(Math.abs(physWidth - expectedPhys) < 1e-6, `width ${physWidth} at x=${x} s=${scale}`)
    }
  }
})

test("workspacePill stands off any wallpaper and keeps a fill that already does", () => {
  const seen = (fill, wall) => Colors.contrast(Colors.over(Colors.workspacePill(fill, wall), wall), wall)
  const cream = { ...Colors.parseCss("#f6e8db"), a: 0.54 }, ink = { ...Colors.parseCss("#1a1b26"), a: 0.54 }
  for (const wall of ["#fde5c0", "#ffffff", "#808080", "#16161e", "#000000"].map(Colors.parseCss)) {
    for (const fill of [cream, ink]) {
      assert.ok(seen(fill, wall) >= 1.249, `${seen(fill, wall)}`)
      assert.equal(Colors.workspacePill(fill, wall).a, 0.54)
    }
  }
  const dark = Colors.parseCss("#16161e")
  const kept = Colors.workspacePill(cream, dark)
  assert.deepEqual([kept.r, kept.g, kept.b], [cream.r, cream.g, cream.b])
})

test("a folder on the dock is in the theme's accent, and stands off any wallpaper", () => {
  const base = { background: "#312b20", foreground: "#d3ccb9", dark: "#251d0e", muted: "#948d73", accent: "rgb(241,203,41)" }
  for (const wallpaper of ["#1c170f", "#f1cb29", "#eee1ce"]) {
    const surface = Colors.parseCss(wallpaper)
    for (const accent of [base.accent, "#232342"]) {
      const p = Colors.dockIconPalette({ ...base, accent }, surface)
      assert.ok(Colors.contrast(Colors.parseCss(p.accent), Colors.parseCss(p.background)) >= 4.45)
      if (wallpaper === "#f1cb29" && accent === base.accent) assert.ok(Colors.contrast(Colors.parseCss(p.edge), surface) >= 2.95)
      const art = Art.folderArt("downloads", p, true)
      for (const value of [p.paper, p.accent, p.background]) assert.ok(art.includes(value))
      assert.doesNotMatch(art, /undefined/)
    }
  }
})

test("Hyprland blurs the card and not its shadow, at any opacity", () => {
  const cases = [[0, 0.05], [0.05, 0.03], [0.08, 0.06], [0.36, 0.32], [0.5, 0.44], [1, 0.65]]
  for (const [opacity, cutoff] of cases) assert.equal(Colors.blurIgnoreAlpha(opacity), cutoff)
  for (const a of [0.02, 0.05, 0.1, 0.2, 0.36, 0.5, 0.75, 1]) {
    const cutoff = Colors.blurIgnoreAlpha(a), shadow = Math.min(0.14, a * 0.3)
    assert.ok(Math.round(a * 255) / 255 > cutoff, `card ${a} > ${cutoff}`)
    assert.ok(shadow < cutoff, `shadow ${shadow} < ${cutoff}`)
  }
})
