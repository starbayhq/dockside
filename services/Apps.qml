import QtQuick
import Quickshell
import qs.Commons
import "../core/Apps.js" as AppNames

// The installed apps, as Quickshell knows them from their desktop files.
Item {
  id: apps

  property int revision: 0
  // Turns a window's app id into the desktop id of the app it belongs to.
  readonly property var keyFor: {
    var changed = apps.revision
    return AppNames.create(DesktopEntries)
  }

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

  // As Omarchy launches them: an app that runs in a terminal through its own
  // launcher, which names the window after the app, and the rest in a scope of
  // their own.
  function launch(key) {
    var e = apps.entry(key)
    if (!e) return
    var words = Array.from(e.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(word) })
    if (e.runInTerminal && words.length) Util.execArgv(["omarchy-launch-tui"].concat(words))
    else Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", e.id + ".desktop"])
  }
}
