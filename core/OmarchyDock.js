.pragma library

// Omarchy's own dock: which mode it is in and how to change it.

var MODES = ["always", "first-app", "hidden"]
var CHOICES = ["off", "minimize", "on"]

// Hiding the built-in dock changes shared settings and restores windows.
// Only an explicit one-time request in the settings file can authorize it
// before the welcome card.
function hideDockOnSetup(exists, saved) {
  return exists && saved.onboardingHideDock === true
    && saved.onboardingSeen !== true && saved.onboardingAutoHid !== true
}

function savedMode(on, saved) {
  if (!on) return "off"
  return MODES.indexOf(saved) >= 0 ? saved : "first-app"
}

function savedBackground(saved) {
  return saved === "auto" || saved === "glassy" ? saved : ""
}

// Parse `omarchy plugin list --json` and return true/false for `id`'s enabled
// state, or null when the output cannot be read or omits that plugin.
// Note: Omarchy's `active` field only applies to bar plugins, so service
// plugins like `omarchy.dock` always report `active: false`.
function pluginEnabled(text, id) {
  if (!text || text.length > 524288 || !id) return null
  var list
  try { list = JSON.parse(text) } catch (e) { return null }
  if (!Array.isArray(list)) return null
  for (var i = 0; i < list.length; i++) {
    var p = list[i]
    if (p && p.id === id && typeof p.enabled === "boolean") return p.enabled
  }
  return null
}

// Derive the 3-way Omarchy dock state from live reads:
//   - `choice`:            configured mode ("off" | "minimize" | "on", or "" if unknown)
//   - `active`:            true only when Omarchy's dock is actually on screen
//   - `needsRestart`:      plugin enabled in config yet fails to answer IPC
//   - `needsVisibility`:   plugin disabled outside Dockside while visibility is "off"
function dockState(pluginEnabled, visibility, pluginLoaded) {
  var vis = String(visibility || "").trim()
  var visOn = MODES.indexOf(vis) >= 0
  var known = vis === "off" || visOn
  var needsRestart = pluginEnabled === true && pluginLoaded === false
  var needsVisibility = pluginEnabled === false && vis === "off"
  var active = visOn && pluginEnabled === true && pluginLoaded === true
  var choice = !known ? "" : pluginEnabled === false ? "minimize" : visOn ? "on" : "off"
  return {
    known: known,
    active: active,
    choice: choice,
    needsRestart: needsRestart,
    needsVisibility: needsVisibility
  }
}

// Ordered `omarchy` CLI steps and pre/post config patches to move Omarchy's
// dock to target ("off" | "minimize" | "on").
//   - `prePatch`:  saved BEFORE running CLI steps; abort if saving fails so
//                  restore preferences are never lost.
//   - `postPatch`: saved AFTER all CLI steps succeed (e.g., clearing a saved
//                  background only once it has been restored).
// Minimize-only keeps the glass toggle off. Leaving that mode restores
// the previous background unless the user has already changed it.
function dockPlan(target, state) {
  var vis = String((state && state.visibility) || "").trim()
  var bg = String((state && state.background) || "").trim()
  var enabled = state ? state.pluginEnabled : null
  var mode = savedMode(true, state ? state.savedMode : "")
  var savedBg = savedBackground(state ? state.savedBg : "")
  var curBg = savedBackground(bg)
  var steps = []
  var prePatch = {}
  var postPatch = {}

  if (target === "off") {
    if (MODES.indexOf(vis) >= 0) prePatch.omarchyDockRestore = vis
    if (vis !== "off") steps.push(["omarchy", "dock", "visibility", "off"])
    if (savedBg && bg === "none") steps.push(["omarchy", "dock", "background", savedBg])
    if (savedBg) postPatch.omarchyDockBackgroundRestore = ""
    if (enabled === false) steps.push(["omarchy", "plugin", "enable", "omarchy.dock"])
    return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: false }
  }

  if (target === "minimize") {
    if (MODES.indexOf(vis) >= 0) prePatch.omarchyDockRestore = vis
    if (bg !== "none" && curBg) prePatch.omarchyDockBackgroundRestore = curBg
    if (enabled !== false) steps.push(["omarchy", "plugin", "disable", "omarchy.dock"])
    if (bg !== "none") steps.push(["omarchy", "dock", "background", "none"])
    if (vis === "off") steps.push(["omarchy", "dock", "visibility", mode])
    return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: false }
  }

  if (target === "on") {
    if (savedBg && bg === "none") steps.push(["omarchy", "dock", "background", savedBg])
    if (savedBg) postPatch.omarchyDockBackgroundRestore = ""
    if (vis === "off") steps.push(["omarchy", "dock", "visibility", mode])
    if (enabled === false) steps.push(["omarchy", "plugin", "enable", "omarchy.dock"])
    return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: true }
  }

  return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: false }
}
