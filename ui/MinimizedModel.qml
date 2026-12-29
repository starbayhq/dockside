import QtQuick

// A restored or closed window keeps its place and picture until its tile
// has shrunk away. Menus can only act on windows that are still minimized.
ListModel {
  id: tiles

  required property int visibleCount
  signal startedLeaving()
  property var byKey: ({})

  function at(index) {
    const row = index >= 0 && index < count ? get(index) : null
    return row && !row.leaving ? byKey[row.key] : null
  }

  function sync(windows) {
    if (!windows.length && !count) return
    const map = Object.assign({}, byKey), keys = new Set()
    windows.forEach((w, i) => {
      const key = w.address || "window " + i
      keys.add(key)
      map[key] = w
    })
    byKey = map
    for (let i = 0; i < count; i++) {
      const row = get(i), gone = !keys.delete(row.key)
      if (gone && !row.leaving) startedLeaving()
      if (row.leaving !== gone) setProperty(i, "leaving", gone)
      if (!gone) pending?.delete(row.key)
      else if (i >= visibleCount) forgetLater(row.key)
    }
    keys.forEach(key => tiles.append({ key, leaving: false }))
  }

  // Removing rows during a model notification can crash Qt. Collect both
  // hidden and animated tiles for the next turn, skipping any that returned.
  property var pending: null
  function forgetLater(key) {
    if (!pending) pending = new Set()
    pending.add(key)
    Qt.callLater(tiles.forget)
  }
  function forget() {
    const done = pending, map = Object.assign({}, byKey)
    pending = null
    for (let i = count - 1; i >= 0; i--) {
      const row = get(i)
      if (!row.leaving || !done.has(row.key)) continue
      delete map[row.key]
      remove(i)
    }
    byKey = map
  }
}
