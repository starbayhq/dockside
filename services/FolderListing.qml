import QtQuick
import Quickshell.Io
import "../core/Folders.js" as Folders

// What is in a folder: for an open popup or a level below it (limit is
// Folders.SHOWN_MAX), or the newest three for a closed stack. A closed plain
// folder (0) needs none of this.
Item {
  id: listing

  required property var files
  required property string path
  required property string sort
  required property int limit

  property var result: null
  property string previous: ""
  readonly property var entries: result ? result.items : []
  readonly property string directory: path.replace(/\/+$/, "") || "/"
  readonly property string source: JSON.stringify([path, sort])
  readonly property string script: decodeURIComponent(Qt.resolvedUrl("../scripts/list-folder.py").toString().replace(/^file:\/\//, ""))

  // Read the properties themselves: a binding can still have the previous limit
  // when onLimitChanged starts a scan.
  function request() { return JSON.stringify([path, sort, limit]) }
  function refresh(now) {
    soon.stop()
    scan.submit(Folders.listCommand(script, path, sort, limit), request(), now)
  }
  // The scan starts before the popup is built, so both are ready together.
  function openNow() {
    soon.stop()
    previous = ""
    thumbs.submit(null)
    scan.submit(Folders.listCommand(script, path, sort, Folders.SHOWN_MAX),
      JSON.stringify([path, sort, Folders.SHOWN_MAX]), true)
  }
  function reset() {
    result = null
    previous = ""
    thumbs.submit(null)
    refresh()
  }

  DirectoryWatch {
    path: !listing.limit ? "" : listing.result && listing.result.there || listing.directory
    node: listing.result ? listing.result.node : ""
    // A file still being written changes without a word, so look again.
    onChanged: { listing.noticed(); again.restart() }
  }
  Connections {
    target: listing.limit ? listing.files : null
    function onDirty(dir) { if (dir === listing.directory) listing.noticed() }
    function onThumbsReady(keys) {
      const entries = listing.entries
      let next
      for (let i = 0; i < entries.length; ++i) {
        const entry = entries[i]
        if (entry.thumb || !keys.has(entry.key)) continue
        if (!next) next = entries.slice()
        next[i] = Object.assign({}, entry, { thumb: "local" })
      }
      if (!next) return
      // The last scan lacked these pictures. If they are evicted, the same
      // scan text must be able to request them again.
      listing.previous = ""
      listing.result = Object.assign({}, listing.result, { items: next })
    }
  }
  // Not restarted by every change: a busy folder has to get there too.
  function noticed() { if (!soon.running) soon.start() }
  Timer { id: soon; interval: 250; onTriggered: listing.refresh() }
  Timer { id: again; interval: 2000; onTriggered: listing.refresh() }

  // A pending second look belongs to the old directory, even when another
  // one has already been opened in this reader.
  onDirectoryChanged: again.stop()
  onSourceChanged: reset()
  onLimitChanged: {
    previous = ""
    if (limit === 3 && result && !result.failed) {
      // A closing popup leaves the stack its first three.
      result = Object.assign({}, result, { sample: true, items: entries.slice(0, 3) })
      thumbs.submit(files.thumbCommand(path, entries), request())
      if (scan.activeRevision !== -1 || scan.queued) refresh()
    } else if (limit === 0) {
      again.stop()
      reset()
    } else {
      thumbs.submit(null)
      if ((scan.activeRevision === -1 && !scan.queued) || scan.group !== request()) refresh()
    }
  }
  Component.onCompleted: refresh()

  Worker {
    id: scan
    // list-folder.py sends one JSON line. Consume it on exit so a closed
    // stack doesn't keep a second copy of the full listing in stdout.
    property string reply: ""
    onRevisionChanged: reply = ""
    stdout: SplitParser {
      onRead: function(line) {
        if (scan.current) scan.reply = scan.reply ? "invalid" : line
      }
    }
    onDone: function(ok) {
      var text = ok ? reply : ""
      reply = ""
      if (text && listing.previous === text) return
      listing.previous = text
      var result = Folders.parseListing(text, listing.path, listing.limit)
      result.sample = listing.limit === 3
      listing.result = result
      thumbs.submit(listing.files.thumbCommand(listing.path, listing.entries), listing.request())
    }
  }

  // Makes the thumbnails, a line for each. A batch that runs out of time is
  // followed by one with the rest, without the file it got stuck on.
  Worker {
    id: thumbs
    property string more: ""
    property string reading: ""
    onStarted: { more = ""; reading = "" }
    stdout: SplitParser {
      onRead: function(line) {
        if (!thumbs.current) return
        if (line === "stale") listing.noticed()
        else if (/^reading [a-f0-9]{32}$/.test(line)) thumbs.reading = line.slice(8)
        else if (/^more [a-f0-9]{32}$/.test(line)) thumbs.more = line.slice(5)
        else if (/^[a-f0-9]{32}$/.test(line)) listing.files.thumbReady(line)
      }
    }
    onDone: function(ok) {
      const key = ok ? more : reading
      reading = "" // A batch that can't start never says it started.
      if (!key || queued || group !== listing.request()) return
      const index = listing.entries.findIndex(e => e.key === key)
      if (index >= 0) submit(listing.files.thumbCommand(listing.path, listing.entries.slice(ok ? index : index + 1)), group)
    }
  }
}
