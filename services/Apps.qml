import QtQuick
import Quickshell
import qs.Commons
import "../core/Apps.js" as AppNames

// The installed apps, as Quickshell knows them from their desktop files.
Item {
  id: apps

  property int revision: 0
  property var pins: []
  readonly property var resolve: {
    var changed = apps.revision
    return AppNames.create(DesktopEntries)
  }
  // Turns a window's app id into the desktop id of the app it belongs to.
  readonly property var keyFor: AppNames.withPins(DesktopEntries, apps.resolve, apps.pins)

  Connections {
    target: DesktopEntries
    function onApplicationsChanged() { apps.revision++ }
  }

  function entry(key) {
    var changed = apps.revision
    return DesktopEntries.byId(key)
  }
  // Gone once the apps have been read and it isn't one of them.
  function missing(key) { return !apps.entry(key) && DesktopEntries.applications.values.length > 0 }
  function name(key) {
    var e = apps.entry(key)
    return e && e.name ? e.name : key
  }
  function iconNames(key) {
    var e = apps.entry(key)
    return AppNames.iconNames(e && e.icon ? e.icon : "", key)
  }

  // One wait per app across all displays. A window that moves or changes
  // focus isn't the new one, even if another window closed in the meantime.
  property var windows: []
  property var minimized: []
  property var launches: []
  // Only the dot follows pin changes. A request for a particular terminal
  // must still wait for that terminal, even when several share an icon.
  readonly property var launchKeys: launches.map(l => apps.keyFor(l.key))
  property bool interrupted: false
  onInterruptedChanged: if (interrupted && launches.length) launches = []
  function trackLaunch(key) {
    if (interrupted) return
    var others = launches.filter(function(l) { return l.key !== key })
    // Restoring a window that was already parked isn't a new launch.
    var known = new Set(windows.concat(minimized).map(function(w) { return w.toplevel }))
    launches = others.concat([{ key: key, known: known, until: Date.now() + 10000 }])
  }
  onWindowsChanged: if (launches.length) settle()
  function opened(launch, w) {
    if (!w.toplevel || launch.known.has(w.toplevel)) return false
    if (w.key === launch.key) return true
    const key = w.toplevel.appId ? apps.resolve(w.toplevel.appId) : w.key
    return AppNames.launcherKey(DesktopEntries, key, launch.key === "omarchy-terminal",
                                launch.key === "omarchy-browser") === launch.key
  }
  function settle() {
    var now = Date.now()
    launches = launches.filter(function(l) {
      return l.until > now && !windows.some(function(w) { return apps.opened(l, w) })
    })
  }
  // The oldest request expires first. No polling while apps are starting.
  onLaunchesChanged: {
    if (!launches.length) { expiry.stop(); return }
    expiry.interval = Math.max(1, launches[0].until - Date.now())
    expiry.restart()
  }
  Timer { id: expiry; onTriggered: apps.settle() }

  // As Omarchy launches them: an app that runs in a terminal through its own
  // launcher, which names the window after the app, and the rest in a scope of
  // their own.
  function launch(key) {
    var e = apps.entry(key)
    if (!e) return
    apps.trackLaunch(key)
    var words = Array.from(e.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(word) })
    if (e.runInTerminal && words.length) Util.execArgv(["omarchy-launch-tui"].concat(words))
    else Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", e.id + ".desktop"])
  }
}
