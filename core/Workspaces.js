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

// Workspaces that get a section, in number order: those with windows, the first
// `base` (Omarchy's default ones), and the active one, unless nothing is open at
// all and its number would stand alone. With a
// place ({ block, monitor }) only the monitor's own block counts, and the
// workspaces of an unplugged monitor visiting this one, as the bar lists them.
function spaceIds(windows, activeWs, base, place) {
  var ids = {}
  var start = place ? place.block * SLOTS : 0
  var own = function(id) { return !place || spaceBlock(id) === place.block }
  for (var i = 1; i <= (base || 0); i++) ids[start + i] = true
  windows.forEach(function(w) {
    if (w.ws >= 1 && (own(w.ws) || (place.monitor && w.output === place.monitor))) ids[w.ws] = true
  })
  if (activeWs >= 1 && Object.keys(ids).length) ids[activeWs] = true
  return Object.keys(ids).map(Number).sort(function(a, b) {
    return own(a) === own(b) ? a - b : own(a) ? -1 : 1
  })
}

// A section for each workspace, with an item for each app running there, in
// window order: { id, active, items: [{ key, windows }] }. Pass the previous
// result to keep the objects of everything that did not change, so QML
// updates only the icons that did.
function buildSections(windows, activeWs, base, place, previous) {
  var byWs = Object.create(null)
  windows.forEach(function(w) {
    if (w.ws < 1) return
    var here = byWs[w.ws] || (byWs[w.ws] = { keys: Object.create(null), items: [] })
    var item = here.keys[w.key]
    if (item) item.windows.push(w)
    else here.items.push(here.keys[w.key] = { key: w.key, windows: [w] })
  })
  var old = Object.create(null)
  ;(previous || []).forEach(function(s) { old[s.id] = s })
  var out = spaceIds(windows, activeWs, base, place).map(function(id) {
    var before = old[id]
    var section = { id: id, active: id === activeWs, items: byWs[id] ? byWs[id].items : [] }
    if (!before) return section
    section.items = reuse(before.items, section.items.map(function(item) {
      var was = before.items.find(function(i) { return i.key === item.key })
      return was && reuse(was.windows, item.windows) === was.windows ? was : item
    }))
    return before.active === section.active && before.items === section.items ? before : section
  })
  return previous ? reuse(previous, out) : out
}

// The kept apps that have their place at the front. One that is open here shows
// only with its windows, on its workspaces or among the minimized ones.
function atFront(pins, sections, minimized) {
  return pins.filter(function(key) {
    function its(item) { return item.key === key }
    return !minimized.some(its) && !sections.some(function(s) { return s.items.some(its) })
  })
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
