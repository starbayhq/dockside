import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Dock" as Dock

// Runs the dock the way Omarchy's shell does, and lets a story look inside.
ShellRoot {
  id: root

  // What the shell tells its plugins. A story can set these.
  property var bar: null
  property bool sessionLocked: false
  property string installed: ""
  Dock.Dockside {
    id: dock
    shell: root
    manifest: ({ version: root.installed || dock.version })
  }

  // Subscribe only while measuring. Keep timestamps in memory until
  // the animation has finished so the test doesn't poll during a frame.
  property var frames: null
  property var rowChanges: []
  Connections {
    target: root.frames ? dock.dockWindows[0].contentItem.Window.window : null
    function onFrameSwapped() { if (root.frames) root.frames.push(Date.now()) }
  }
  // Find the loader once. Its item and native window may arrive later.
  property var popupFrames: null
  property var popupLoader: null
  onPopupFramesChanged: {
    popupLoader = popupFrames ? [...dock.dockWindows[0].contentItem.data].find(i => i.file?.toString().endsWith("/Overlay.qml")) : null
  }
  Connections {
    target: root.popupLoader?.item?.contentItem.Window.window ?? null
    function onFrameSwapped() { if (root.popupFrames) root.popupFrames.push(Date.now()) }
  }

  // Every window of the dock that is up: the docks, what pops up from them and
  // the settings.
  function windows() {
    var all = []
    function add(w) { if (w && w.contentItem && w.visible !== false && all.indexOf(w) < 0) all.push(w) }
    function lazy(list) { for (var i = 0; i < list.length; i++) if (list[i] && list[i].item) add(list[i].item) }
    dock.dockWindows.forEach(function(w) { add(w); lazy(w.contentItem.data); if (w.data) lazy(w.data) })
    lazy(dock.data)
    // The stock app grid owns a fullscreen overlay inside its loader.
    const launcher = dock.children.find(i => named(i) === "Launcher")
    if (launcher) for (const loader of launcher.children)
      if (loader.item && loader.item.opened) Array.from(loader.item.data).forEach(add)
    return all
  }
  function named(object) { return String(object).split(/_QML|\(|_/)[0].replace(/^QQuick/, "") }
  // Where the parts of a type ("" for any) with these properties are:
  // [window, x, y, width, height].
  function spots(type, wanted) {
    var found = []
    function look(item, window) {
      if (!item.visible || item.opacity === 0) return
      if ((!type || named(item) === type) && Object.keys(wanted).every(function(k) { return JSON.stringify(item[k]) === JSON.stringify(wanted[k]) })) {
        var at = item.mapToItem(window.contentItem, 0, 0), to = item.mapToItem(window.contentItem, item.width, item.height)
        found.push([named(window), at.x, at.y, to.x - at.x, to.y - at.y])
      }
      for (var i = 0; i < item.children.length; i++) look(item.children[i], window)
    }
    root.windows().forEach(function(w) { look(w.contentItem, w) })
    return found
  }
  // The type and texts of everything shown, to find the way around.
  function tree() {
    var out = []
    function look(item, depth) {
      if (!item.visible) return
      if (item.text || item.key || /^[A-Z]/.test(named(item)) && !/^(?:Item|Rectangle|Row|Column|Repeater|Loader|Lazy|Image|MouseArea|Canvas)$/.test(named(item)))
        out.push("  ".repeat(depth) + named(item) + (item.text ? " “" + item.text + "”" : "") + (item.key ? " [" + item.key + "]" : ""))
      for (var i = 0; i < item.children.length; i++) look(item.children[i], depth + 1)
    }
    root.windows().forEach(function(w) { out.push(named(w)); look(w.contentItem, 1) })
    return out
  }

  IpcHandler {
    target: "test"
    // The long-session test makes thousands of these calls. Compiling a
    // new script for each one would count the test's own code as dock memory.
    function windowCount(): int { return dock.windows.length }
    function minimizedCount(): int { return dock.minimizedWindows.length }
    function popupClosed(): bool { return !dock.dockWindows[0].overlayWanted }
    function settled(): bool {
      const w = dock.dockWindows[0]
      return dock.windows.length === 24 && w.animateSections && w.bodyItem.width === w.fit.width
        && w.folderIcon(0)?.entries.length === 3
    }
    function locations(type: string, props: string): string {
      return JSON.stringify(root.spots(type, JSON.parse(props)))
    }
    function inside(type: string): int {
      let count = 0
      function visit(item) {
        if (root.named(item) === type) count++
        for (const child of item.children) visit(child)
      }
      visit(dock.dockWindows[0].contentItem)
      return count
    }
    function run(code: string): string { return JSON.stringify(eval(code)) ?? "null" }
  }
}
