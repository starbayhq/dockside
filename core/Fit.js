.pragma library

// Widths measure length along the chosen edge, including on vertical docks.
// All dimensions are logical pixels. Only the original lists, the requested
// folds and the theme enter the solver. Never measure a live (possibly
// hidden, animating, or already compressed) delegate to decide if it fits.
var STACK_MAX = 3
function minimumSize(size, scale) { return Math.min(size, Math.round(24 * scale)) }
function stackSize(size) { return Math.round(size * 0.82) }
function stackStep(small) { return Math.round(small * 0.42) }
// A fan is one wide slot. Its outer icons keep the same inset as the
// first and last icons of an open row, even when the dock is compressed.
function stackWidth(p, count) {
  var small = stackSize(p.size)
  return count ? 2 * p.side + small + stackStep(small) * (Math.min(count, STACK_MAX) - 1) : 0
}

// The label needs padding on both sides only when it stands alone.
function sectionWidth(p, label, icons) {
  return p.gap + label + Math.max(p.gap, icons)
}

// Every item sits in a cell with `side` before and after its icon, so any
// two neighbors are 2 * side apart: 10, 6 and 4px on the stock theme.
// Dividers, labels and the edges add `gap`. The inset across the dock is
// separate: it must fit the running mark, which needs no room between icons.
function spacing(density, sm, md) {
  // Two insets must fit a 4px mark, a 2px gap and a pixel at either edge.
  md = Math.max(4, md)
  if (density === "dense")
    return { side: Math.round(md / 3), gap: Math.max(1, Math.round(sm / 4)),
             inset: Math.max(4, Math.round(md * 2 / 3)), dot: 3 }
  if (density === "compact")
    return { side: Math.round(md / 2), gap: Math.max(1, Math.round(sm / 2)), inset: md, dot: 4 }
  return { side: Math.round((md + sm) / 2), gap: sm, inset: md, dot: 4 }
}

function rowWidth(p, count) {
  return count * p.cell
}

// A stack can still be closing when its contents or a neighboring row
// change. Bound every intermediate frame using the full widths at the new
// size.
function animationFits(input, p) {
  return p.level === 0 && p.expandedWidth <= input.available
}

function metrics(input, p, size, tightness) {
  function space(n, min) { return n - Math.round(Math.max(0, n - min) * tightness) }
  p.size = size
  p.inset = space(input.md, Math.max(4, Math.ceil(size * 0.08)))
  p.slot = size + 2 * p.inset
  p.side = space(input.side, 1)
  p.cell = size + 2 * p.side
  p.gap = space(input.sm, 2)
  // The first and last icons keep the distance they have across the dock.
  p.edge = Math.max(0, p.gap + p.inset - p.side)
  // Round icons fill about 89% of their box. Window frames fill its full
  // width, but already have spare height on a vertical dock.
  p.cardPad = input.vertical ? 0 : space(Math.round(size * 0.055), 0)
  p.sectionGap = space(Math.min(input.sm, input.xs), 1)
  p.font = Math.max(Math.round(12 * input.scale), Math.round(size * 0.36))
  p.moreWidth = p.cell
}

// Mirror the rows in DockWindow, including the separators and their
// gaps. A folded group's count is the number reachable by opening the stack.
function measure(input, p) {
  var width = 2 * p.edge, slots = 0, sections = 0
  function add(w) {
    if (w <= 0) return
    width += w + (slots++ ? p.gap : 0)
  }
  if (p.button) add(p.cell)
  if (p.pins) add(p.pins * p.cell)
  var lead = slots > 0
  input.sections.forEach(function(s) {
    var r = p.rows[s.key]
    if (!r.visible) return
    // Leave room for bold, multi-digit labels even at the icon floor.
    r.label = Math.max(Math.round(p.size / 3), Math.ceil(p.font * s.digits) + 2 * p.gap)
    var icons = r.folded ? stackWidth(p, r.count) : rowWidth(p, r.count)
    sections += (sections ? p.sectionGap : 0) + sectionWidth(p, r.label, icons)
  })
  if (lead && sections) add(1)
  add(sections)
  if (p.folders) { if (slots) add(1); add(p.folders * p.cell) }
  var minimized = p.rows.minimized
  if (minimized.count) {
    add(1)
    add(2 * p.cardPad + (minimized.folded ? stackWidth(p, minimized.count) : rowWidth(p, minimized.count)))
  }
  if (p.overflow) add(p.moreWidth)
  p.width = width
  return width
}

// A title or focus change can replace the window lists without changing
// any dimensions. With room to spare only the rows with changed counts
// or folds need measuring. A compressed layout also depends on priority.
function refit(input, before, prev) {
  if (!before || !prev || input.available !== before.available || input.vertical !== before.vertical
      || input.size !== before.size || input.scale !== before.scale || input.md !== before.md
      || input.side !== before.side || input.sm !== before.sm || input.xs !== before.xs
      || input.button !== before.button || input.pins !== before.pins || input.folders !== before.folders
      || input.sections.length !== before.sections.length || input.hot !== before.hot) return plan(input, prev)
  var tray = input.minimized, oldTray = before.minimized
  if (tray.count !== oldTray.count || tray.folded !== oldTray.folded || tray.foldable !== oldTray.foldable
      || tray.visit !== oldTray.visit) return plan(input, prev)

  var width = prev.width, expanded = prev.expandedWidth, rows = prev.rows
  for (var i = 0; i < input.sections.length; i++) {
    var s = input.sections[i], old = before.sections[i]
    if (s.key !== old.key || s.digits !== old.digits || s.visit !== old.visit
        || (prev.level && s.active !== old.active)) return plan(input, prev)
    if (s.folded === old.folded && s.count === old.count) continue
    if (prev.level) return plan(input, prev)
    var now = s.folded ? stackWidth(prev, s.count) : rowWidth(prev, s.count)
    var was = old.folded ? stackWidth(prev, old.count) : rowWidth(prev, old.count)
    width += Math.max(prev.gap, now) - Math.max(prev.gap, was)
    // A fold trades one width for another but leaves the fully open
    // layout unchanged. Only a new or departed app changes that bound.
    if (s.count !== old.count) {
      expanded += Math.max(prev.gap, rowWidth(prev, s.count)) - Math.max(prev.gap, rowWidth(prev, old.count))
    }
    if (rows === prev.rows) rows = Object.assign({}, rows)
    rows[s.key] = { count: s.count, folded: s.folded, visible: true, label: rows[s.key].label }
  }
  if (rows === prev.rows) return prev
  if (width > input.available) return plan(input, prev)
  return Object.assign({}, prev, { width: width, expandedWidth: expanded, rows: rows })
}

function priorityKey(input) {
  return input.hot + "/" + input.sections.filter(function(s) { return s.active }).map(function(s) { return s.key }).join()
}

function plan(input, prev) {
  var room = Math.max(0, input.available)
  var p = { rows: {}, button: input.button, pins: input.pins, folders: input.folders, overflow: false, level: 0 }
  var groups = input.sections.concat([input.minimized])
  groups.forEach(function(g) {
    p.rows[g.key] = { count: g.count, folded: g.folded, visible: true }
  })
  // Require headroom to reverse a cut, except when the user changes
  // workspace or stops hovering a row. The whole dock might fit again.
  var previous = prev && prev.overflow && prev.priority !== priorityKey(input) ? null : prev
  var margin = Math.round(8 * input.scale)
  function fits(level) {
    p.level = level
    return measure(input, p) <= room - (previous && level < previous.level ? margin : 0)
  }
  function done() {
    // Opening one row doesn't change its neighbors. Keep their objects
    // and the list of visible workspace numbers when the cut stays put.
    var ids = []
    if (!p.level) p.expandedWidth = p.width
    groups.forEach(function(g) {
      var row = p.rows[g.key], old = prev && prev.rows[g.key]
      if (!p.level && row.folded && row.count)
        p.expandedWidth += Math.max(0, rowWidth(p, row.count) - stackWidth(p, row.count))
      if (old && old.count === row.count && old.folded === row.folded
          && old.label === row.label && old.visible === row.visible) p.rows[g.key] = old
      if (g !== input.minimized && row.visible) ids.push(g.key)
    })
    p.ids = prev && prev.ids.length === ids.length && ids.every(function(id, i) { return id === prev.ids[i] })
      ? prev.ids : ids
    return p
  }

  // While an output resizes even the end padding can be too wide.
  // With nothing to put behind », leave only the padding that fits.
  if (!input.sections.length && !input.minimized.count && !p.button && !p.pins && !p.folders) {
    metrics(input, p, input.size, 0)
    p.edge = Math.min(p.edge, Math.floor(room / 2))
    p.width = 2 * p.edge
    return done()
  }

  // First close up the spaces. Keep the vertical room for the running dots.
  var steps = Math.max(1, input.md, input.xs, input.sm)
  for (var i = 0; i <= steps; i++) {
    metrics(input, p, input.size, i / steps)
    if (fits(i / steps)) return done()
  }

  // Previously visited rows can fold again under pressure, in visit order.
  // Never trade the row being opened or the active one for an idle stack.
  var folds = groups.filter(function(g) {
    return !g.active && g.key !== input.hot && !g.folded && g.foldable !== false && g.count > (g.extra ? 1 : 0)
  }).sort(function(a, b) {
    return a.visit - b.visit || b.count - a.count
  })
  for (var j = 0; j < folds.length; j++) {
    p.rows[folds[j].key].folded = true
    if (fits(1 + (j + 1) / groups.length)) return done()
  }

  var floor = minimumSize(input.size, input.scale)
  for (var size = input.size - 1; size >= floor; size--) {
    metrics(input, p, size, 1)
    if (fits(2 + (input.size - size) / (input.size - floor))) return done()
  }
  // An item disappearing must never *introduce* overflow through hysteresis.
  if (p.width <= room && !(previous && previous.overflow)) return done()
  overflow(input, p, room, previous && previous.overflow ? previous : null, margin)
  return done()
}

// Start with » and keep prefixes, so positions agree with the source
// model. Search long rows without visiting every icon.
function overflow(input, p, room, prev, margin) {
  p.overflow = true
  // Keep the counts used for this cut. Metadata-only updates must not reset
  // the scroll position of a long overflow list.
  p.source = input
  p.level = 4
  p.button = false
  p.pins = 0
  p.folders = 0
  p.gap = Math.min(p.gap, Math.floor(room / 4))
  p.edge = Math.min(p.edge, Math.floor(room / 4))
  p.moreWidth = Math.min(p.cell, room - p.edge * 2)
  Object.keys(p.rows).forEach(function(k) {
    p.rows[k].count = 0
    p.rows[k].visible = false
  })
  p.priority = priorityKey(input)
  function fitsCut(before, after) {
    return measure(input, p) <= room - (prev && after > before ? margin : 0)
  }
  function tryFlag(obj, key, before) {
    obj[key] = true
    if (!fitsCut(before, true)) obj[key] = false
  }
  function fill(obj, key, max, before) {
    var lo = obj[key], hi = max
    while (lo < hi) {
      var mid = Math.ceil((lo + hi) / 2)
      obj[key] = mid
      if (fitsCut(before, mid)) lo = mid
      else hi = mid - 1
    }
    obj[key] = lo
  }
  function showNumber(s) {
    if (s.extra) return
    var before = prev && prev.rows[s.key]
    tryFlag(p.rows[s.key], "visible", before && before.visible)
  }
  function keep(g, first) {
    var r = p.rows[g.key]
    if (!g.count || (!g.extra && !r.visible)) return
    var before = prev && prev.rows[g.key]
    if (r.folded) {
      r.count = g.count
      // Beyond three, more apps add no width to a fan.
      if (!fitsCut(before && before.count, Math.min(STACK_MAX, r.count))) r.count = 0
    } else fill(r, "count", first ? 1 : g.count, before && before.count)
  }
  // Qt's Array.sort can reorder equal priorities. Preserve dock order
  // within each group so a short edge doesn't skip arbitrary numbers.
  var primary = [], visited = [], occupied = [], empty = []
  input.sections.forEach(function(s) {
    if (s.key === input.hot) primary.unshift(s)
    else if (s.active) primary.push(s)
    else if (s.visit >= 0) visited.push(s)
    else if (s.count) occupied.push(s)
    else empty.push(s)
  })
  var trayFirst = input.hot === input.minimized.key
  if (trayFirst) primary.unshift(input.minimized)
  var others = visited.concat(occupied, empty)
  // Leave one app to choose in the current and hovered rows before
  // spending the last few cells on other workspace numbers.
  primary.forEach(showNumber)
  primary.forEach(function(g) { keep(g, true) })
  others.forEach(showNumber)
  primary.forEach(function(g) { keep(g, false) })
  if (input.button) tryFlag(p, "button", prev && prev.button)
  if (!trayFirst) keep(input.minimized, false)
  others.forEach(function(g) { keep(g, false) })
  fill(p, "pins", input.pins, prev && prev.pins)
  fill(p, "folders", input.folders, prev && prev.folders)
  measure(input, p)
}

// Without a layout to subtract, the keyboard menu gets the entire dock,
// including folded rows. Each number works even if its workspace is empty.
function hidden(input, p) {
  if (!p) p = { button: false, pins: 0, folders: 0, rows: { minimized: { count: 0 } } }
  var out = []
  function rest(kind, key, from, count) {
    for (var i = from; i < count; i++) out.push({ kind: kind, key: key, index: i })
  }
  if (input.button && !p.button) out.push({ kind: "button" })
  rest("pin", "", p.pins, input.pins)
  input.sections.forEach(function(s) {
    var r = p.rows[s.key]
    if (!r || !r.visible) out.push({ kind: "workspace", key: s.key })
    rest("app", s.key, r ? r.count : 0, s.count)
  })
  rest("folder", "", p.folders, input.folders)
  rest("minimized", "minimized", p.rows.minimized.count, input.minimized.count)
  return out
}
