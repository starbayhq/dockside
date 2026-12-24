import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "../core/Art.js" as Art
import "../core/Colors.js" as Colors
import "../core/Folders.js" as Folders

// Behind the folders on the dock: pictures for their files, and copying files
// into them. Loaded once there is a folder.
Item {
  id: files

  required property var dock
  readonly property var theme: dock.theme

  readonly property string cacheDir: {
    var path = Quickshell.env("XDG_CACHE_HOME") || ""
    return path[0] === "/" ? path : Quickshell.env("HOME") + "/.cache"
  }
  readonly property string thumbDir: cacheDir + "/dockside/thumbs/"
  readonly property string previewScript: decodeURIComponent(Qt.resolvedUrl("../scripts/previews.py").toString().replace(/^file:\/\//, ""))

  function expandPath(path) { return String(path).replace(/^~(?=\/|$)/, Quickshell.env("HOME")) }
  function open(path) { Quickshell.execDetached(["xdg-open", files.expandPath(path)]) }

  // Something changed in a folder that its own watch may not have seen.
  signal dirty(string dir)

  // ---- drawings ---------------------------------------------------------------

  // Folders and files without a thumbnail, as Omarchy's Files draws them, in
  // the theme's colors. As SVG addresses, drags can take them like any picture.
  readonly property real radius: Math.min(10, Style.cornerRadius)
  readonly property var basePalette: {
    var c = files.theme.named, css = files.theme.css
    var fg = Commons.Color.foreground, bg = Commons.Color.background
    return {
      background: css(bg),
      foreground: css(fg),
      lighter: c.lighter_background || css(Qt.tint(bg, Qt.rgba(fg.r, fg.g, fg.b, 0.12))),
      dark: c.dark_background || css(Qt.darker(bg, 1.3)),
      muted: c.muted || css(Commons.Color.muted),
      accent: css(Commons.Color.accent),
      colors: c,
      radius: files.radius,
      font: "monospace"
    }
  }
  // For the popups' card, and for the dock, where the paper is lighter or it
  // would sink into it.
  readonly property var popupPalette: Colors.fitPalette(files.basePalette, Commons.Color.popups.background)
  readonly property var dockPalette: {
    var fg = Commons.Color.foreground
    return Colors.fitPalette(Object.assign({}, files.basePalette, {
      lighter: files.theme.css(Qt.tint(Commons.Color.background, Qt.rgba(fg.r, fg.g, fg.b, 0.3)))
    }), files.theme.backdrop)
  }
  readonly property var iconPalette: Colors.dockIconPalette(files.basePalette, files.theme.backdrop)

  // Each drawing once per theme.
  property var drawn: new Map()
  onPopupPaletteChanged: drawn = new Map()
  onDockPaletteChanged: drawn = new Map()
  onIconPaletteChanged: drawn = new Map()
  function draw(key, make) {
    var known = files.drawn
    if (!known.has(key)) known.set(key, files.theme.svg(make()))
    return known.get(key)
  }

  // A folder's own icon on the dock, by its name in the icon theme.
  function folderIcon(icon) {
    var palette = files.iconPalette
    return files.draw("folder " + icon, function() { return Art.folderArt(Art.placeGlyph(icon), palette, true) })
  }
  function kindIcon(entry, onDock) {
    if (onDock && entry.dir) return files.folderIcon("folder")
    var kind = Folders.fileKind(entry), ext = entry.dir ? "" : entry.ext
    var palette = onDock ? files.dockPalette : files.popupPalette
    // Every sound has a wave of its own.
    if (kind === "audio") return files.theme.svg(Art.kindArt(kind, ext, String(entry.name || ""), palette))
    return files.draw((onDock ? "dock " : "popup ") + kind + " " + ext, function() { return Art.kindArt(kind, ext, "", palette) })
  }

  // ---- thumbnails -------------------------------------------------------------

  // { key: true } of the ones made here, added in batches so that a folder full
  // of them updates its view once.
  property var thumbs: ({})
  property var fresh: []
  function thumbReady(key) {
    files.fresh.push(key)
    if (!batch.running) batch.start()
  }
  Timer {
    id: batch
    interval: 80
    onTriggered: {
      var next = Object.assign({}, files.thumbs)
      files.fresh.forEach(function(k) { next[k] = true })
      files.fresh = []
      // The next listing finds older ones again.
      Object.keys(next).slice(0, -2048).forEach(function(k) { delete next[k] })
      files.thumbs = next
    }
  }

  // What makes the missing ones, or null. The folder is passed once, so even
  // 120 long names fit on a command line.
  function thumbCommand(folder, entries) {
    var args = []
    entries.forEach(function(e) {
      var kind = Folders.thumbKind(e)
      if (kind && e.key && !files.thumbs[e.key]) args.push(e.name, e.key, kind)
    })
    return Folders.previewCommand(files.previewScript, folder, args, false)
  }

  // The desktop's own thumbnail goes first: the listing has checked it.
  function thumbnail(entry) {
    if (entry.thumb && entry.thumb !== "local") return Folders.fileUrl(files.cacheDir + "/thumbnails/" + entry.thumb) + "?v=" + entry.key
    if (entry.key && (entry.thumb === "local" || files.thumbs[entry.key])) return Folders.fileUrl(files.thumbDir + entry.key + ".png")
    return ""
  }

  // ---- copying ----------------------------------------------------------------

  function copyInto(folder, paths) {
    var script = decodeURIComponent(Qt.resolvedUrl("../scripts/copy-into.sh").toString().replace(/^file:\/\//, ""))
    var dest = files.expandPath(folder.path)
    copier.createObject(files, { destination: dest }).submit(["bash", script, dest].concat(paths))
  }
  Component {
    id: copier
    Worker {
      id: copy
      required property string destination
      stdout: StdioCollector { id: said; waitForEnd: true }
      onDone: function(ok) {
        if (!ok) {
          const leftover = String(said.text || "").trim()
          files.dock.notify(/^\.dockside-[a-zA-Z0-9]{8}$/.test(leftover)
            ? files.dock.t("drop.cleanupFailed", leftover) : files.dock.t("drop.copyFailed"))
        }
        files.dirty(copy.destination.replace(/\/+$/, "") || "/")
        copy.destroy()
      }
    }
  }
}
