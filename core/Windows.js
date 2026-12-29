.pragma library
.import "Workspaces.js" as Workspaces

// Windows as the dock sees them: the next one to focus, minimized ones, the
// ones that ask for attention and the rows of their menus.

// Omarchy parks minimized windows on this special workspace and tags them with
// `omarchy-minimized-from-<id>` so they can return where they came from.
var MINIMIZED_WORKSPACE = "special:minimized"
var MINIMIZED_THUMBS = 8
var MINIMIZED_THUMB_SIZE = 128

// Hyprland's lastIpcObject supplies Qt sequences, including tags and size.
// Copy them before retaining them across a refresh of the IPC object.
function ipcList(value) {
  return Array.isArray(value) || value instanceof Array ? Array.from(value) : []
}

// One or two windows stay separate even under pressure. A visited stack
// stays open until the pointer leaves the dock or another row needs room.
// A card on its way out still takes a place, but no longer keeps the stack.
function minimizedGroup(count, visit, staying) {
  var foldable = (staying === undefined ? count : staying) >= 3
  return { key: "minimized", extra: true, count: count, visit: visit,
           foldable: foldable, folded: foldable && visit < 0 }
}

function minimizedOrigin(tags) {
  if (!Array.isArray(tags)) return 0
  for (var i = 0; i < tags.length; i++) {
    var m = /^omarchy-minimized-from-([1-9][0-9]{0,9})\*?$/.exec(String(tags[i] || ""))
    if (m && Workspaces.canVisit(Number(m[1]))) return Number(m[1])
  }
  return 0
}

function minimizedOriginTags(tags) {
  if (!Array.isArray(tags)) return []
  var out = []
  for (var i = 0; i < tags.length; i++) {
    var tag = String(tags[i] || "")
    if (/^omarchy-minimized-from-[0-9]+$/.test(tag) && out.indexOf(tag) < 0) out.push(tag)
  }
  return out
}

// Plain-text tooltip for a minimized window: bounded and stripped of control
// or directional characters, avoiding duplication when title matches app name.
function minimizedTooltip(appName, title) {
  function clean(s, max) {
    return clip(String(s || "").replace(/[\x00-\x1f\x7f-\x9f\u061c\u200b-\u200f\u202a-\u202e\u2060-\u206f]/g, " "), max)
  }
  var app = clean(appName, 48)
  var win = clean(title, 96)
  if (app && win) return app.toLowerCase() === win.toLowerCase() ? app : app + " — " + win
  return win || app
}

// Every minimized card shares a 16:10 frame, including icon-only cards.
function minimizedCardSize(iconSize) {
  var width = typeof iconSize === "number" && isFinite(iconSize) && iconSize > 0 ? Math.round(iconSize) : 36
  return { width: width, height: Math.round(width * 10 / 16) }
}

// Re-verify a minimized window by its Wayland handle before acting on it.
function liveMinimized(original, minimizedList) {
  if (!original || !original.toplevel || !Array.isArray(minimizedList)) return null
  for (var i = 0; i < minimizedList.length; i++) {
    var w = minimizedList[i]
    if (w && w.toplevel === original.toplevel) return w
  }
  return null
}

// A menu can outlive a window, or even its address. A pin spans every
// workspace (ws === null).
function liveWindows(original, windows, key, ws) {
  var handles = new Set(original.map(function(w) { return w.toplevel }))
  return windows.filter(function(w) {
    return w.toplevel && handles.has(w.toplevel) && w.key === key && (ws === null || w.ws === ws)
  })
}

// A new window changes the choices and the Close all count too. A focus
// change that only reorders the same windows can keep the menu open.
function sameChoices(original, windows, key, ws) {
  var remaining = new Set(original.map(function(w) { return w.toplevel }))
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (w.key === key && (ws === null || w.ws === ws) && !remaining.delete(w.toplevel)) return false
  }
  return remaining.size === 0
}

// The window a click on an app brings forward: the one after the focused one,
// so repeated clicks cycle; null when there is none.
function nextWindow(list) {
  if (!list.length) return null
  for (var i = 0; i < list.length; i++) if (list[i].focused) return list[(i + 1) % list.length]
  return list[0]
}

// The marks under an icon, one per window up to three, in nextWindow's order.
// `bar` is the focused window's mark, -1 when none has the focus.
// Reuse the ten possible results. Folding a row often leaves every mark
// unchanged and shouldn't invalidate the bindings of all its dots.
var marks = [[], [], [], []]
function windowMarks(windows, hidden) {
  var count = Math.min(windows.length, 3)
  var bar = -1
  if (!hidden) {
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].focused) { bar = Math.min(i, count - 1); break }
    }
  }
  if (!marks[count][bar + 1]) marks[count][bar + 1] = Object.freeze({ count: count, bar: bar })
  return marks[count][bar + 1]
}

// An app's windows as the rows of its menu. Titles are read only now: they
// change too often in a busy terminal to rebuild a section for. The handle
// tells the window even if another one takes its address.
function windowChoices(windows) {
  return windows.map(function(w) {
    return { toplevel: w.toplevel, title: clip(w.toplevel && w.toplevel.title, 128) }
  })
}

// Special workspaces can share a negative ID. Only the one visible
// over this display's normal workspace participates in hiding.
function visibleOn(w, ws, monitor) {
  if (w.monitor && w.monitor !== monitor) return false
  if (!w.special) return w.ws === ws
  var active = monitor?.lastIpcObject?.specialWorkspace?.name
  return !!active && (w.special === active || w.special === "special:" + active)
}

// How far the dock can extend either way from its center before it
// meets a window, in logical pixels. Ignore the current slide and fold.
function edgeClearance(windows, area, edge, depth, center, ws, monitor) {
  var x = area.x, y = area.y, right = x + area.width, bottom = y + area.height
  var vertical = edge === "left" || edge === "right"
  var middle = vertical ? y + center : x + center
  var room = Infinity
  if (edge === "left") right = Math.min(right, x + depth)
  else if (edge === "right") x = Math.max(x, right - depth)
  else if (edge === "top") bottom = Math.min(bottom, y + depth)
  else y = Math.max(y, bottom - depth)
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (!w.at || !w.size || w.size[0] <= 0 || w.size[1] <= 0) continue
    if (w.at[0] + w.size[0] <= x || w.at[0] >= right || w.at[1] + w.size[1] <= y || w.at[1] >= bottom) continue
    // A floating window can straddle two displays. Scrolled tiles and
    // windows on a workspace no longer in view must not cross that seam.
    if (w.monitor && w.monitor !== monitor) {
      if (!w.floating || !visibleOn(w, w.monitor.activeWorkspace?.id, w.monitor)) continue
    } else if (!visibleOn(w, ws, monitor)) continue
    var start = w.at[vertical ? 1 : 0], end = start + w.size[vertical ? 1 : 0]
    room = Math.min(room, Math.max(start - middle, middle - end))
    if (room <= 0) return 0
  }
  return room
}

function scratchpadOpen(monitor) {
  var ipc = monitor && monitor.lastIpcObject
  var special = ipc && ipc.specialWorkspace
  return !!special && (special.name === "special:scratchpad" || special.name === "scratchpad")
}

function clip(s, n) {
  s = String(s || "").replace(/\s+/g, " ").trim()
  return s.length > n ? s.slice(0, n - 1) + "…" : s
}

function sameBadges(before, after) {
  for (var address in before) if (before[address] !== after[address]) return false
  for (var added in after) if (!(added in before)) return false
  return true
}

function attentionAddress(event, data) {
  if (event === "activewindowv2" && data === "") return "none"
  if (!data) return ""
  // Hyprland normally supplies lowercase hex without the prefix.
  if (/^[0-9a-f]+$/.test(data)) return "0x" + data
  var hex = String(data).trim().replace(/^0x/i, "").toLowerCase()
  return /^[0-9a-f]+$/.test(hex) ? "0x" + hex : ""
}

// IPC can precede Wayland deactivating the old client. An empty workspace
// is an explicit change ("none"), distinct from an absent or invalid report.
function disputedFocus(focus, active, event, address) {
  if (!active) return undefined
  if (event === "activewindowv2" && address) focus = address
  if (focus === active.address || (event === "closewindow" && focus === address)) return undefined
  return focus
}

// Hyprland can report urgency just before the same window gains focus.
// Keep the original deadline per address so one app cannot delay another
// or keep its own pulse alive by repeating the event.
function updateAttention(current, windows, now, event, data, active) {
  var requests = current.requests
  var addr = attentionAddress(event, data)
  if (event) {
    if (!addr) return current
    var requested = requests[addr] !== undefined
    if (event === "urgent" ? !requested : requested) {
      requests = Object.assign({}, requests)
      if (event === "urgent") requests[addr] = now
      else delete requests[addr]
    }
  }

  if (active === undefined) active = windows.find(function(w) { return w.focused })
  var focus = disputedFocus(current.focus, active, event, addr)
  if (event && requests === current.requests && focus === current.focus) return current
  var next = { requests: requests, urgent: current.urgent, nextAt: 0 }
  if (focus) next.focus = focus
  // In the common case only the order of focus events is in dispute.
  // Keep the same badge map so none of the icons has to recheck it.
  var pending = Object.keys(requests).length
  if (requests === current.requests && !pending) return focus === current.focus ? current : next
  // A focus change can arrive with several apps still asking for attention.
  // For short lists a direct scan costs less than building an index.
  // On busy desktops walk the windows once, tracking just the requests.
  var live = null
  if (pending > 2 && windows.length > 32) {
    live = Object.create(null)
    for (var i = 0; pending && i < windows.length; i++) {
      var key = windows[i].address
      if (typeof requests[key] === "number" && !live[key]) {
        live[key] = true
        pending--
      }
    }
  }
  next.requests = {}
  next.urgent = {}
  for (var address in requests) {
    var mapped = live ? live[address] : windows.some(function(win) { return win.address === address })
    var showAt = requests[address] + 150
    // Wait out a missing handle or disputed focus only during the grace period.
    var disputed = focus && focus !== address && now < showAt
    // Both Wayland handles can briefly report activated during a handoff.
    if (mapped ? active && active.address === address && !disputed : now >= showAt) continue
    var stopAt = showAt + 4800 // Four 1200 ms pulse cycles.
    next.requests[address] = requests[address]
    if (now >= showAt) next.urgent[address] = now < stopAt ? "pulse" : "steady"
    var deadline = now < showAt ? showAt : stopAt
    if (deadline > now && (!next.nextAt || deadline < next.nextAt)) next.nextAt = deadline
  }
  // A new request can still be in its grace period, or focus may have
  // switched between unrelated windows. Leave visible badges alone.
  if (sameBadges(current.urgent, next.urgent)) next.urgent = current.urgent
  return next
}

function windowUrgency(windows, urgent) {
  var result = ""
  for (var i = 0; i < windows.length; i++) {
    var state = urgent[windows[i].address]
    if (state === "pulse") return state
    if (state) result = state
  }
  return result
}

// Whether any window in a list of section/shelf items is marked urgent.
function itemsUrgent(items, urgent) {
  if (!items || !items.length || !urgent) return false
  for (var i = 0; i < items.length; i++) {
    var ws = items[i].windows
    if (!ws) continue
    for (var j = 0; j < ws.length; j++) if (urgent[ws[j].address]) return true
  }
  return false
}
