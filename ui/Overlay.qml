import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// The window for everything that opens from a dock: menus, workspace previews,
// folders, the welcome card and the icon being dragged. It is made when one of
// them is wanted and goes shortly after the last, so the dock's own window can
// stay small.
PanelWindow {
  id: overlay

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  readonly property var menus: dockWindow.menus

  screen: dockWindow.screen
  color: "transparent"
  WlrLayershell.namespace: "dockside-overlay"
  WlrLayershell.layer: WlrLayer.Top
  // Keep the grab through » and its context menus. Exclusive ends the grab.
  readonly property bool wantsKeyboard: !dockWindow.obscured && (dockWindow.folderOpen || menus.open)
  WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  anchors {
    top: dockWindow.position !== "bottom"
    bottom: dockWindow.position !== "top"
    left: dockWindow.position !== "right"
    right: dockWindow.position !== "left"
  }
  readonly property bool vertical: dockWindow.vertical
  implicitWidth: vertical ? dockWindow.dockExtent + dockWindow.popupRoom : 0
  implicitHeight: vertical ? 0 : dockWindow.dockExtent + dockWindow.popupRoom
  exclusionMode: ExclusionMode.Ignore

  // ---- where there is room ------------------------------------------------------

  // This window spans the bar's and the dock's own space. Keep every popup
  // between them.
  readonly property int gap: dockWindow.gap
  readonly property int screenX: screen && dockWindow.position === "right" ? screen.width - width : 0
  readonly property int screenY: screen && dockWindow.position === "bottom" ? screen.height - height : 0
  function inset(edge, outside) {
    if (dockWindow.position === edge) return dockWindow.dockExtent
    return Math.max(0, (dockWindow.barEdge === edge ? dockWindow.barSize : 0) - outside)
  }
  readonly property real minX: gap + inset("left", screenX)
  readonly property real minY: gap + inset("top", screenY)
  readonly property real maxX: width - gap - inset("right", screen ? screen.width - width - screenX : 0)
  readonly property real maxY: height - gap - inset("bottom", screen ? screen.height - height - screenY : 0)
  readonly property real roomWidth: Math.max(0, maxX - minX)
  readonly property real roomHeight: Math.max(0, maxY - minY)
  readonly property var room: ({
    maxWidth: Qt.binding(function() { return overlay.roomWidth }),
    maxHeight: Qt.binding(function() { return overlay.roomHeight })
  })

  // Next to the dock and centered on what opened it, or with the point `offset`
  // along the popup there. `center` stands in for the item's own.
  function placement(popup, item, offset, center) {
    const w = dockWindow
    const at = w.startInset + (center === undefined ? w.itemCenter(w.popupAnchor(item)) : center)
    const start = Math.round(at - (offset === undefined ? w.lengthOf(popup) / 2 : offset))
    return vertical
      ? Qt.point(w.leading ? minX : maxX - popup.width, Math.max(minY, Math.min(maxY - popup.height, start)))
      : Qt.point(Math.max(minX, Math.min(maxX - popup.width, start)), w.leading ? minY : maxY - popup.height)
  }
  function place(popup, compute) {
    popup.x = Qt.binding(function() { return compute().x })
    popup.y = Qt.binding(function() { return compute().y })
  }

  mask: Region {
    item: contextMenu.item
    Region { item: preview.item && preview.item.visible ? preview.item : null }
    Region { item: folder.item && folder.item.visible ? folder.item : null }
    Region { item: quickLook.item && quickLook.item.visible ? quickLook.item : null }
    Region { item: overflow.item }
    Region { item: welcome.item }
  }

  HyprlandFocusGrab {
    active: overlay.wantsKeyboard
    windows: [overlay.dockWindow, overlay]
    onCleared: { overlay.menus.close(); if (!overlay.dockWindow.draggingOut) overlay.dockWindow.closeFolder() }
  }

  // ---- the icon being dragged ---------------------------------------------------

  Loader {
    active: overlay.dockWindow.iconDragging
    z: 10
    x: overlay.dockWindow.screenX - overlay.screenX + overlay.dockWindow.dragAt.x - width / 2
    y: overlay.dockWindow.screenY - overlay.screenY + overlay.dockWindow.dragAt.y - height / 2
    sourceComponent: SmoothIcon {
      readonly property var w: overlay.dockWindow
      readonly property var folder: overlay.dock.config.folders[w.dragFolder]
      pixels: w.pixels
      width: w.iconSize
      height: w.iconSize
      source: folder ? overlay.dock.files.folderIcon(folder.icon) : w.dragKey ? overlay.dock.iconFor(w.dragKey) : ""
      // Let go now and it leaves the dock.
      opacity: w.dropsOff ? 0.4 : 0.9
      scale: w.dropsOff ? 0.82 : 1
      Behavior on scale { NumberAnimation { duration: overlay.dock.duration(140); easing.type: Easing.OutCubic } }
    }
  }

  // ---- a workspace's preview ----------------------------------------------------

  Lazy {
    id: preview
    wanted: overlay.dockWindow.previewOpen
    z: 5
    file: Qt.resolvedUrl("Preview.qml")
    values: Object.assign({
      dockWindow: overlay.dockWindow,
      section: Qt.binding(function() { return overlay.dockWindow.previewSection })
    }, overlay.room)
    onLoaded: overlay.place(item, function() {
      const section = preview.item ? preview.item.section : null, w = overlay.dockWindow
      return section ? overlay.placement(preview.item, section, undefined, w.bodyStart + w.stripStart(section) + section.openLength / 2)
        : Qt.point(0, 0)
    })
  }

  // ---- an open folder, and Quick Look beside it -----------------------------------

  Lazy {
    id: folder
    // It stays loaded between one folder and the next.
    property bool used: false
    readonly property bool open: overlay.dockWindow.folderOpen
    onOpenChanged: if (open) used = true
    wanted: open || used
    z: 6
    file: Qt.resolvedUrl("folders/FolderPopup.qml")
    values: Object.assign({
      dockWindow: overlay.dockWindow,
      folderItem: Qt.binding(function() { return overlay.dockWindow.openFolderItem })
    }, overlay.room)
    onLoaded: overlay.place(item, function() {
      const popup = folder.item
      return popup ? overlay.placement(popup, popup.folderItem, overlay.vertical ? popup.height / 2 : popup.anchorX) : Qt.point(0, 0)
    })
  }

  // The side of the folder with the most room, or the one away from the dock
  // when a whole thumbnail fits there.
  readonly property var lookRoom: {
    const f = folder.item
    if (!f || !f.lookEntry) return null
    const sides = [
      { edge: "left", width: f.x - gap - minX, height: roomHeight },
      { edge: "right", width: maxX - f.x - f.width - gap, height: roomHeight },
      { edge: "top", width: roomWidth, height: f.y - gap - minY },
      { edge: "bottom", width: roomWidth, height: maxY - f.y - f.height - gap }
    ]
    const inward = vertical ? (dockWindow.leading ? "right" : "left") : (dockWindow.leading ? "bottom" : "top")
    function score(side) {
      const size = Math.min(side.width, side.height - 44)
      return side.edge === inward && size >= 216 ? Infinity : size
    }
    return sides.reduce(function(best, side) { return score(side) > score(best) ? side : best })
  }
  Lazy {
    id: quickLook
    wanted: !!folder.item && folder.item.visible && !!folder.item.lookEntry
    z: 7
    file: Qt.resolvedUrl("folders/QuickLook.qml")
    values: ({
      files: overlay.dock.files,
      maxW: Qt.binding(function() { return overlay.lookRoom ? Math.min(900, overlay.lookRoom.width) : 0 }),
      maxH: Qt.binding(function() { return overlay.lookRoom ? overlay.lookRoom.height : 0 }),
      entry: Qt.binding(function() { return folder.item && folder.item.visible ? folder.item.lookEntry : null })
    })
    onLoaded: overlay.place(item, function() {
      const f = folder.item, side = overlay.lookRoom, look = quickLook.item
      if (!f || !side || !look) return Qt.point(0, 0)
      const x = side.edge === "left" ? f.x - look.width - overlay.gap
        : side.edge === "right" ? f.x + f.width + overlay.gap : f.x + f.anchorX - look.width / 2
      const y = side.edge === "top" ? f.y - look.height - overlay.gap
        : side.edge === "bottom" ? f.y + f.height + overlay.gap : f.y + (f.height - look.height) / 2
      return Qt.point(Math.max(overlay.minX, Math.min(overlay.maxX - look.width, Math.round(x))),
        Math.max(overlay.minY, Math.min(overlay.maxY - look.height, Math.round(y))))
    })
  }

  // ---- menus ----------------------------------------------------------------------

  Lazy {
    id: overflow
    wanted: overlay.menus.overflowOpen
    focus: true
    z: 8
    file: Qt.resolvedUrl("OverflowMenu.qml")
    values: Object.assign({ dockWindow: overlay.dockWindow }, overlay.room)
    onLoaded: overlay.place(item, function() {
      const w = overlay.dockWindow, list = overflow.item
      return list ? overlay.placement(list, w.overflowButton, w.lengthOf(list) - w.lengthOf(w.overflowButton) / 2) : Qt.point(0, 0)
    })
  }

  Lazy {
    id: contextMenu
    wanted: overlay.menus.open && !overlay.menus.overflowOpen
    z: 8
    file: Qt.resolvedUrl("ContextMenu.qml")
    values: Object.assign({ dockWindow: overlay.dockWindow }, overlay.room)
    onLoaded: overlay.place(item, function() {
      return contextMenu.item ? overlay.placement(contextMenu.item, overlay.menus.anchor) : Qt.point(0, 0)
    })
    // The folder it opened over gets the keys back.
    onWantedChanged: if (!wanted && folder.item && folder.item.visible) folder.forceActiveFocus()
  }

  // ---- the welcome card -----------------------------------------------------------

  Lazy {
    id: welcome
    wanted: overlay.dockWindow.welcomeOpen
    z: 9
    file: Qt.resolvedUrl("Welcome.qml")
    values: Object.assign({ dockWindow: overlay.dockWindow }, overlay.room)
    onLoaded: {
      const card = item, w = overlay.dockWindow, button = w.appsButton
      overlay.place(card, function() {
        return button.visible ? overlay.placement(card, button, Math.max(w.lengthOf(button) / 2, Math.round(24 * Style.fontScale)))
          : overlay.placement(card, w.bodyItem, 0, w.bodyStart)
      })
      card.anchorOffset = Qt.binding(function() {
        const target = w.startInset + (button.visible ? w.itemCenter(button) : w.bodyStart + w.fit.edge + w.cellSize / 2)
        return target - (overlay.vertical ? card.y : card.x)
      })
    }
  }
}
