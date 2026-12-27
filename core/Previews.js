.pragma library

// Window previews: which outputs may be captured now, and where each window
// goes in a small picture of its workspace.

// A disappearing connector can outlive its Wayland screen or vice versa.
// Presence is enough for the popup and its icons, never for a capture.
function outputPresent(monitor, screens, monitors) {
  if (!monitor || !monitor.name || monitor.name === "FALLBACK") return false
  if (!screens || !monitors || monitors.indexOf(monitor) < 0) return false
  if (!(monitor.width > 0 && monitor.height > 0)) return false
  return screens.some(function(s) { return s && s.name === monitor.name && s.width > 0 && s.height > 0 })
}

// hyprctl JSON contains arrays. Quickshell's lastIpcObject exposes Qt
// sequences that inherit from Array but fail Array.isArray().
function lockReasons(report) {
  var reasons = report && report.solitaryBlockedBy
  return Array.isArray(reasons) || reasons instanceof Array ? reasons : null
}

function monitorLocked(monitor) {
  var reasons = lockReasons(monitor && monitor.lastIpcObject)
  return !!reasons && reasons.indexOf("LOCK") >= 0
}

// WORKSPACE short-circuits Hyprland's lock check, so its absence of LOCK
// proves nothing. Missing or malformed reports also block capture.
function unlocked(report) {
  var reasons = lockReasons(report)
  return !!reasons && reasons.every(function(reason) {
    return typeof reason === "string" && reason !== "LOCK" && reason !== "WORKSPACE"
  })
}

function awake(report) {
  return !!report && report.dpmsStatus === true && (report.disabled === undefined || report.disabled === false)
}

// { name: id } of the displays that are on, from the compositor's own report,
// and none at all while the session is locked or the report makes no sense.
function awakeOutputs(text) {
  var list
  try { list = JSON.parse(text) } catch (e) { return {} }
  if (!Array.isArray(list) || !list.every(unlocked)) return {}
  var out = {}
  list.filter(awake).forEach(function(m) { if (m.name && Number.isInteger(m.id) && m.id >= 0) out[m.name] = m.id })
  return out
}

// Fit both the workspace and the actual captured frame without stretching.
// Until the first frame arrives the source size can be empty.
function fitSize(width, height, maxWidth, maxHeight) {
  if (!(width > 0 && height > 0 && maxWidth > 0 && maxHeight > 0)) return { width: 0, height: 0 }
  var scale = Math.min(maxWidth / width, maxHeight / height)
  return { width: width * scale, height: height * scale }
}

// The monitor's area in layout coordinates (logical pixels), turned with it.
function monitorArea(monitor) {
  var scale = monitor.scale > 0 ? monitor.scale : 1
  var turned = monitor.transform % 2 === 1
  var w = (turned ? monitor.height : monitor.width) / scale
  var h = (turned ? monitor.width : monitor.height) / scale
  return { x: monitor.x, y: monitor.y, width: w, height: h }
}

// Windows of a workspace placed in a box of boxW x boxH that stands for the
// monitor: [{ address, x, y, width, height, z }], the most recently focused
// on top. Windows without a known place are left out.
// Each tile gives up `inset` on every side: scaled down, the gaps between
// windows are under a pixel and the tiles would run together.
function previewLayout(windows, area, boxW, boxH, inset) {
  if (!(area.width > 0 && area.height > 0 && boxW > 0 && boxH > 0)) return []
  var sx = boxW / area.width
  var sy = boxH / area.height
  var g = inset || 0
  return windows.filter(function(w) {
    return w.at && w.size && w.size[0] > 0 && w.size[1] > 0
  }).map(function(w) {
    return {
      address: w.address,
      x: Math.round((w.at[0] - area.x) * sx) + g,
      y: Math.round((w.at[1] - area.y) * sy) + g,
      width: Math.max(1, Math.round(w.size[0] * sx) - g * 2),
      height: Math.max(1, Math.round(w.size[1] * sy) - g * 2),
      z: -(Number.isFinite(w.focusHistory) && w.focusHistory >= 0 ? w.focusHistory : Number.MAX_SAFE_INTEGER)
    }
  })
}

// Captures require an actual intersection. A painted edge can reach a
// pixel farther, even when the rest of the tile is outside the clip.
function tileInView(t, boxW, boxH, margin) {
  return t.x < boxW + margin && t.y < boxH + margin
    && t.x + t.width > -margin && t.y + t.height > -margin
}

// A top-right badge can extend past a tiny tile, or be completely out of
// view on a wide one. Its 1.25x pulse adds an eighth of its size per side.
function badgeInView(t, boxW, boxH, size, inset) {
  var badge = { x: t.x + t.width - inset - size, y: t.y + inset, width: size, height: size }
  return tileInView(badge, boxW, boxH, Math.ceil(size / 8) + 1)
}

// Keep the full layout and click targets. Only the most recently used
// visible tiles get streams, and only while their monitor still agrees
// with the workspace. A scrolling workspace can have many offscreen tiles.
var LIVE_PREVIEWS = 4

function previewCaptures(layout, byAddress, monitor, boxW, boxH) {
  var live = {}
  if (!monitor) return live
  layout.filter(function(t) {
    var w = byAddress[t.address]
    return w && w.toplevel && w.monitor === monitor && tileInView(t, boxW, boxH, 0)
  }).sort(function(a, b) { return b.z - a.z })
    .slice(0, LIVE_PREVIEWS).forEach(function(t) { live[t.address] = byAddress[t.address].toplevel })
  return live
}
