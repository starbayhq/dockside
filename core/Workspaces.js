.pragma library

// Which workspaces get a section, in what order, and what each one shows.
//
// windows: [{ key, ws, address, focused }]  (ws >= 1 only)

function isSpaceId(id) {
  return /^[1-9][0-9]?$/.test(String(id))
}

// You can visit workspaces outside the range the dock reorders.
function canVisit(id) {
  return (typeof id === "number" || typeof id === "string")
    && /^[1-9][0-9]{0,9}$/.test(String(id)) && Number(id) <= 2147483647
}

// The layout in a file under Omarchy's workspace-layouts: a workspace's own, or
// the default for all.
function savedLayout(text) {
  var m = /(?:mode|default) = "(dwindle|scrolling|floating)"/.exec(String(text || ""))
  return m ? m[1] : ""
}

// The labels keep their numbers. Moving the fourth section to the first
// slot rotates [4, 3, 2, 1]: 4 goes to 1, each other id to its predecessor.
// Only visible slots participate, within one Omarchy monitor's block of ten.
function workspacePath(ids, from, to) {
  if (from === to || from < 0 || to < 0 || from >= ids.length || to >= ids.length) return []
  var path = ids.slice(Math.min(from, to), Math.max(from, to) + 1)
  for (var i = 0; i < path.length; i++) {
    if (!isSpaceId(path[i]) || Math.floor((path[i] - 1) / 10) !== Math.floor((path[0] - 1) / 10)
        || (i && path[i] <= path[i - 1])) return []
  }
  return from > to ? path.reverse() : path
}

function rotateSlots(values, path) {
  var out = Object.assign({}, values)
  for (var i = 0; i < path.length; i++) {
    var from = path[i], to = path[(i + path.length - 1) % path.length]
    if (values[from] !== undefined) out[to] = values[from]
    else delete out[to]
  }
  return out
}

// Compare the handle's travel with the halfway point of each neighbor.
// Use resting widths, never the positions of icons sliding under the mouse.
function workspaceGap(widths, spacing, from, dx) {
  var step = dx < 0 ? -1 : 1
  var offset = 0, to = from
  for (var i = from + step; i >= 0 && i < widths.length; i += step) {
    var distance = widths[i] + spacing
    if (Math.abs(dx) < offset + distance / 2) break
    offset += distance
    to = i
  }
  return { to: to, offset: offset * step }
}

// Omarchy gives every monitor its own block of ten workspaces: the first
// monitor it met has 1-10, the next 11-20, and so on. Super + 3 and the bar
// both speak of the third workspace of the monitor's block.
var SLOTS = 10

function spaceBlock(id) {
  return Math.floor((Number(id) - 1) / SLOTS)
}

function spaceSlot(id) {
  return (Number(id) - 1) % SLOTS + 1
}

// As when Omarchy appends workspaces from an unplugged display, go after
// the last occupied slot. Only fill a gap if the last slot is taken.
function nextWorkspace(block, reserved) {
  if (!Number.isInteger(block) || block < 0) return 0
  var start = block * SLOTS, next = start + 1, gap = 0
  for (var id = start + 1; id <= start + SLOTS && canVisit(id); id++) {
    if (reserved.has(id)) next = id + 1
    else if (!gap) gap = id
  }
  return next <= start + SLOTS && canVisit(next) ? next : gap
}

// Omarchy's monitors/workspaces file, "block\tconnector\tidentity" per line,
// as connector -> block for the monitors plugged in now.
function parseMonitorBlocks(text) {
  var out = {}
  String(text || "").split("\n").forEach(function(line) {
    var m = /^(\d+)\t([^\t]+)\t.+$/.exec(line)
    if (m) out[m[2]] = Number(m[1])
  })
  return out
}

// Until Omarchy has written its file, the workspace a monitor shows is in
// its own block, as the bar decides.
function monitorBlock(blocks, name, activeWs) {
  if (blocks && name && typeof blocks[name] === "number") return blocks[name]
  return activeWs >= 1 ? spaceBlock(activeWs) : 0
}

// A section for each workspace, with an item for each app running there, in
// window order: { id, active, items: [{ key, windows }] }. Group the windows
// while collecting workspace numbers. A visiting workspace can have a mix
// of old and new output names while a display is being unplugged.
function buildSections(windows, activeWs, base, place, previous) {
  var ids = {}, byWs = Object.create(null)
  var start = place ? place.block * SLOTS : 0
  var own = function(id) { return !place || spaceBlock(id) === place.block }
  for (var slot = 1; slot <= (base || 0); slot++) ids[start + slot] = null
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i], ws = w.ws
    if (!(ws >= 1)) continue
    if (!byWs[ws]) byWs[ws] = []
    byWs[ws].push(w)
    // On a full display a visiting workspace keeps its old ID. Its apps
    // are on the receiving display, even if its old number is shown as
    // an empty slot on the other one. Until an output is known use the ID.
    if (!ids[ws] && (place && place.monitor && w.output ? w.output === place.monitor : own(ws)))
      ids[ws] = byWs[ws]
  }
  // The active number never stands alone on an otherwise empty display.
  if (activeWs >= 1 && !ids[activeWs] && Object.keys(ids).length) ids[activeWs] = null
  var numbers = Object.keys(ids).map(Number).sort(function(a, b) {
    return own(a) === own(b) ? a - b : own(a) ? -1 : 1
  })
  var old = Object.create(null)
  ;(previous || []).forEach(function(s) { old[s.id] = s })
  var out = numbers.map(function(id) {
    var before = old[id], active = id === activeWs
    var items = groupApps(ids[id] || [], before && before.items)
    return before && before.active === active && before.items === items ? before : { id: id, active: active, items: items }
  })
  return previous ? reuse(previous, out) : out
}

// Opening or closing a window usually leaves every other workspace untouched.
// The common case needs no new app objects. Interleaved windows of the same
// app go through grouping below, which also preserves unchanged items.
function sameWindows(windows, items) {
  var n = 0
  for (var i = 0; i < items.length; i++) {
    var item = items[i], group = item.windows
    for (var j = 0; j < group.length; j++) {
      if (group[j] !== windows[n++] || group[j].key !== item.key) return false
    }
  }
  return n === windows.length
}

function groupApps(windows, previous) {
  if (previous && sameWindows(windows, previous)) return previous
  var keys = new Map(), items = []
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i], index = keys.get(w.key)
    if (index !== undefined) items[index].windows.push(w)
    else {
      keys.set(w.key, items.length)
      items.push({ key: w.key, windows: [w] })
    }
  }
  if (!previous) return items
  // Closing the first app shifts every other one. Look up their new
  // positions in the same map instead of searching the old row for each.
  for (var j = 0; j < previous.length; j++) {
    var was = previous[j], at = keys.get(was.key)
    if (at !== undefined && reuse(was.windows, items[at].windows) === was.windows) items[at] = was
  }
  return reuse(previous, items)
}

// Selecting a workspace only changes which number is active. A missing
// number in this display's block is empty. Outside it, buildSections also
// knows about windows moving between displays.
function withActive(groups, activeWs, previous, block) {
  if (!groups.length || activeWs < 1) return groups
  var i = groups.findIndex(function(s) { return s.id === activeWs })
  if (i < 0) {
    if (spaceBlock(activeWs) !== block) return null
    var at = 0, expanded = groups.slice()
    while (at < groups.length && spaceBlock(groups[at].id) === block && groups[at].id < activeWs) at++
    var empty = previous && previous[at]
    expanded.splice(at, 0, empty && empty.id === activeWs && empty.active && !empty.items.length
      ? empty : { id: activeWs, active: true, items: [] })
    return previous ? reuse(previous, expanded) : expanded
  }
  var old = previous && previous[i], out = groups.slice()
  var items = groups[i].items
  out[i] = old && old.active && old.id === activeWs && old.items === items
    ? old : { id: activeWs, active: true, items: items }
  return previous ? reuse(previous, out) : out
}

// The kept apps that have their place at the front. One that is open here shows
// only with its windows, on its workspaces or among the minimized ones.
function atFront(pins, sections, minimized) {
  // Only the pins need indexing, even with hundreds of windows.
  var remaining = new Set(pins)
  for (var i = 0; i < minimized.length && remaining.size; i++) remaining.delete(minimized[i].key)
  for (var j = 0; j < sections.length && remaining.size; j++) {
    var items = sections[j].items
    for (var k = 0; k < items.length && remaining.size; k++) remaining.delete(items[k].key)
  }
  return pins.filter(function(key) { return remaining.has(key) })
}

// What a row shows while some of it still shrinks away: the keys it had that are
// gone now, each right after the nearest one before it that stays.
function withLeaving(before, next) {
  var out = next.slice()
  before.forEach(function(key, n) {
    if (next.indexOf(key) >= 0) return
    var at = 0
    for (var p = n - 1; p >= 0 && !at; p--) at = out.indexOf(before[p]) + 1
    out.splice(at, 0, key)
  })
  return out
}

// `next`, or `before` itself when it holds the same things in the same order.
function reuse(before, next) {
  return before.length === next.length && next.every(function(n, i) { return n === before[i] }) ? before : next
}
