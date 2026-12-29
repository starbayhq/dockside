.pragma library
.import "Folders.js" as Folders

// The settings: what each may be, its default, and what follows from it.

var DENSITIES = ["relaxed", "compact", "dense"]

// The dock's own corners: Theme takes Hyprland's rounding, Rounded the
// radius set in the settings, Square none.
function dockRadius(config, rounding) {
  return config.corners === "square" ? 0 : config.corners === "rounded" ? config.radius : Math.max(0, rounding)
}

// A shape inset by `pad` inside one rounded by `outer`: concentric corners,
// so the gap between the two curves stays `pad` all the way round.
function innerRadius(outer, pad) {
  return Math.max(0, outer - pad)
}

function hasBackground(config) {
  return config.background !== "none" && config.opacity > 0
}

// How long an animation meant to take `ms` runs: "theme" follows Omarchy's
// animations toggle (`omarchy toggle animations`), "reduced" runs it in half
// the time whatever Omarchy says, "off" skips it.
function motionDuration(mode, ms, themeOff) {
  if (mode === "off" || (mode === "theme" && themeOff)) return 0
  return mode === "reduced" ? Math.round(ms / 2) : ms
}

// Only a visible bar reserves an edge. A conflict changes the live position,
// never the preference saved on disk.
var DOCK_EDGES = ["top", "bottom", "left", "right"]

function availablePositions(barEdge) {
  return DOCK_EDGES.filter(function(edge) { return edge !== barEdge })
}

function nearestEdge(x, y, width, height, positions) {
  var distance = { top: y, bottom: height - y, left: x, right: width - x }
  return positions.reduce(function(a, b) { return distance[a] <= distance[b] ? a : b })
}

function dockPosition(preferred, barEdge) {
  if (preferred !== barEdge) return preferred
  return { top: "bottom", bottom: "top", left: "right", right: "left" }[preferred]
}

// The apps kept in the dock, by desktop id. No more than this many show: it is
// a short row. Ones that aren't installed don't count, so all stay in the list.
var PINS_MAX = 24
function pins(value) {
  if (!Array.isArray(value)) return []
  var seen = new Set()
  return value.filter(function(id) {
    if (typeof id !== "string" || !/^[^\/\x00-\x1f\x7f]{1,255}$/.test(id) || seen.has(id)) return false
    seen.add(id)
    return true
  })
}

// The list with one app in another place, or gone when `to` is below 0.
function movePin(list, id, to) {
  var rest = list.filter(function(other) { return other !== id })
  if (to >= 0) rest.splice(Math.min(to, rest.length), 0, id)
  return rest
}

// A grid drop on either side of the same icon shouldn't reorder the
// running or temporarily uninstalled pins between its visible neighbors.
function pinBefore(list, id, before, after) {
  if (id === before || id === after) return list
  var to = list.indexOf(before), from = list.indexOf(id)
  if (to < 0) {
    // A reinstalled app can push the saved list past the display limit.
    // The last gap is just after the final icon in this row.
    var previous = list.indexOf(after)
    to = previous < 0 ? list.length : previous + 1
  }
  return movePin(list, id, from >= 0 && from < to ? to - 1 : to)
}

// Settings from disk: anything unexpected falls back to the default, and keys
// this version doesn't know are left out here but kept in the file.
function normalizeConfig(raw) {
  var c = raw && typeof raw === "object" ? raw : {}
  function choice(v, list, def) { return list.indexOf(v) >= 0 ? v : def || list[0] }
  function number(v, lo, hi, def) {
    return typeof v === "number" && isFinite(v) ? Math.max(lo, Math.min(hi, Math.round(v))) : def
  }
  return {
    // Appearance: the dock's background and corners.
    background: choice(c.background, ["theme", "bar", "black", "accent", "none"]),
    opacity: number(c.opacity, 0, 100, 36),
    blur: c.blur == null || c.blur === true,
    shadow: c.shadow == null || c.shadow === true,
    border: c.background !== "none" && c.border === true,
    corners: choice(c.corners, ["theme", "rounded", "square"]),
    radius: number(c.radius, 0, 32, 12),
    density: choice(c.density, DENSITIES, "compact"),
    // Icons.
    iconSize: number(c.iconSize, 24, 64, 36),
    iconSet: typeof c.iconSet === "string" && /^[a-z0-9_][a-z0-9._+-]*$/.test(c.iconSet) ? c.iconSet : "",
    hover: choice(c.hover, ["scale", "lift", "glow", "none"]),
    attention: choice(c.attention, ["bounce", "pulse", "off"]),
    // Animations: "theme" follows Omarchy's toggle, "reduced" shortens them.
    motion: choice(c.motion, ["theme", "reduced", "off"]),
    // Behavior: "smart" hides while a window reaches under the dock.
    position: choice(c.position, DOCK_EDGES, "bottom"),
    autohide: choice(c.autohide, ["off", "smart", "always"], "smart"),
    // The button at the dock's start: "menu" (Omarchy's menu), "grid" (the
    // app launcher) or "hidden".
    menuButton: choice(c.menuButton, ["menu", "grid", "hidden"], "grid"),
    // Workspaces you're not on fold into a small stack of icons.
    collapse: c.collapse !== false,
    // A section with one app folds too; off, that app shows full size.
    collapseSingle: c.collapseSingle === true,
    // Workspaces 1-5 (as on Omarchy's bar) get a section even when empty.
    defaultSpaces: c.defaultSpaces === true,
    // Each workspace's layout (tiling, scrolling, floating) under its number.
    layoutIcons: c.layoutIcons === true,
    previews: c.previews !== false,
    minimizedPreviews: c.minimizedPreviews !== false,
    // Coding agents: their state as a badge, their logo on the terminal.
    agentStatus: c.agentStatus !== false,
    agentIcons: c.agentIcons !== false,
    onboardingSeen: c.onboardingSeen === true,
    onboardingAutoHid: c.onboardingAutoHid === true,
    pins: pins(c.pins),
    folders: Folders.folders(c)
  }
}
