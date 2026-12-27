import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Services" as Services
import "Stock" as Stock
import "Dock" as Dock

// Both runs start a fresh shell with the app library Omarchy normally
// provides. Only the selected dock is instantiated.
ShellRoot {
  id: root
  settings.watchFiles: false
  property var bar: null
  property var appLibrary: Services.AppLibrary {}
  property string visibility: "always"
  property string edge: "bottom"
  property var shellConfig: ({ dock: { visibility: root.visibility, position: root.edge, pinned: [] } })
  readonly property bool animates: !Commons.Style.reduceMotion
  property var defaultsConfig: ({})
  readonly property bool stock: Quickshell.env("MEASURE_STOCK") === "1"
  Loader {
    id: dock
    sourceComponent: root.stock ? stockDock : dockside
    onLoaded: item.shell = root
  }
  Component { id: stockDock; Stock.Dock {} }
  Component { id: dockside; Dock.Dockside {} }
  function panel() {
    return root.stock ? dock.item.dockOn(Quickshell.screens[0]) : dock.item.dockWindows[0]
  }
  // Both docks have slots with a key and a hover state. Only Dockside
  // has other workspaces' copies of them, folded under their stacks.
  function slot(key) {
    const content = panel().contentItem
    function find(item) {
      if (!item.visible) return null
      if (item.key === key && item.hovered !== undefined && (root.stock || item.ws === 1))
        return item
      for (const child of item.children) {
        const hit = find(child)
        if (hit) return hit
      }
      return null
    }
    const hit = find(content)
    const center = hit.mapToItem(content, hit.width / 2, hit.height / 2)
    return { x: center.x, y: center.y, hovered: hit.hovered }
  }
  // Only count swaps in the explicit frame runs and hover warm-up.
  property bool recording: Quickshell.env("MEASURE_FRAMES") === "1"
  property int swaps: 0
  Connections {
    target: root.recording && dock.item ? root.panel()?.contentItem?.Window.window ?? null : null
    function onFrameSwapped() { root.swaps++ }
  }
  IpcHandler {
    target: "test"
    function run(code: string): string { return JSON.stringify(eval(code)) ?? "null" }
  }
}
