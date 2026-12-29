import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import "folders"

// The window for everything that opens from a dock: menus, workspace previews,
// folders, the welcome card and the icon being dragged. It is made when one of
// them is wanted and goes shortly after the last, so the dock's own window can
// stay small. Load each popup on demand with declarative bindings. Passing
// Qt.binding values to setSource retains JS objects after each visit.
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
  // Size the surface before creating a popup. Headers and separators
  // are shorter than a normal row. A submenu can need more rows.
  readonly property int requestedRoom: {
    const w = dockWindow
    if (menus.overflowOpen || w.folderOpen || w.iconDragging || w.welcomeOpen) return w.popupRoom
    if (w.menuOpen) {
      const menu = vertical ? Look.menuMaxWidth
        : menus.entries.length * Look.menuRowHeight + 2 * (Look.menuMargin + Border.top(Look.borderSpec))
      return Math.min(w.popupRoom, menu + 2 * gap)
    }
    if (!w.previewOpen) return 0
    const picture = vertical ? Math.ceil(w.previewWidth) : w.previewHeight
    return Math.min(w.popupRoom, picture + 2 * (gap + w.previewPad))
  }
  // Keep the largest allocation until release so leaving a popup or
  // folding a group under the pointer doesn't resize its surface.
  property int reservedRoom: 0
  onRequestedRoomChanged: if (requestedRoom > reservedRoom) reservedRoom = requestedRoom
  readonly property int depth: dockWindow.dockExtent + Math.min(dockWindow.popupRoom, Math.max(reservedRoom, requestedRoom))
  implicitWidth: vertical ? depth - cut : 0
  implicitHeight: vertical ? 0 : depth - cut
  exclusionMode: ExclusionMode.Ignore

  // ---- where there is room ------------------------------------------------------

  // Lay out against the original full strip, independently of the Wayland
  // buffer. In particular, narrowing the buffer must not reflow a grid.
  readonly property int stripWidth: vertical ? depth : screen ? screen.width : 0
  readonly property int stripHeight: !vertical ? depth : screen ? screen.height : 0
  readonly property int gap: dockWindow.gap
  readonly property int screenX: screen && dockWindow.position === "right" ? screen.width - stripWidth : 0
  readonly property int screenY: screen && dockWindow.position === "bottom" ? screen.height - stripHeight : 0
  function inset(edge, outside) {
    if (dockWindow.position === edge) return dockWindow.dockExtent
    return Math.max(0, (dockWindow.barEdge === edge ? dockWindow.barSize : 0) - outside)
  }
  readonly property real minX: gap + inset("left", screenX)
  readonly property real minY: gap + inset("top", screenY)
  readonly property real maxX: stripWidth - gap - inset("right", screen ? screen.width - stripWidth - screenX : 0)
  readonly property real maxY: stripHeight - gap - inset("bottom", screen ? screen.height - stripHeight - screenY : 0)
  readonly property real roomWidth: Math.max(0, maxX - minX)
  readonly property real roomHeight: Math.max(0, maxY - minY)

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

  // For a single card, leave out the empty ends of the strip and the
  // unused space behind the card. Keep the dock side for its slide-in.
  // A fan, a drag or overlapping popups need the whole strip.
  readonly property var bounds: {
    const w = dockWindow
    if (!screen || !w.overlayWanted) return null
    const full = { before: 0, after: 0, depth: depth }
    if (w.iconDragging || w.welcomeOpen || (w.folderOpen && (w.menuOpen || w.previewOpen))) return full
    const p = w.menuOpen ? (menus.contextOpen ? contextMenu.item : overflow.item)
      : w.folderOpen ? folder.item : preview.item
    if (!p || !p.visible || !p.width || !p.height) return null
    // An unscanned folder can replace the placeholder grid with a fan
    // before the compositor has applied the layer's initial margins.
    if (w.folderOpen && (!p.listing || p.view === "fan" || p.lookEntry)) return full
    let start = w.along(p.at), end = start + w.lengthOf(p)
    if (w.menuOpen) {
      // Keep every dock icon within this layer's span. When a right
      // click starts outside the cached layer, growing it to the new
      // menu can leave Hyprland sending keys to the window behind it.
      const edge = w.startInset + w.bodyStart
      start = Math.min(start, edge)
      end = Math.max(end, edge + w.lengthOf(w.bodyItem))
    }
    return {
      before: start - gap,
      after: w.lengthOf(screen) - end - gap,
      depth: w.dockExtent + (vertical ? p.width : p.height) + 2 * gap
    }
  }
  // Grow only. A rescan or a move to another preview can need more room,
  // but closing one mustn't resize the layer under the pointer.
  property var reserved: null
  // The empty layer can outlive a turn or a resolution change. Its old
  // margins could add up to more than the new edge's entire length.
  readonly property int span: screen ? dockWindow.lengthOf(screen) : 0
  onSpanChanged: if (!dockWindow.overlayWanted) reserved = null
  onVerticalChanged: if (!dockWindow.overlayWanted) reserved = null
  onBoundsChanged: {
    if (!bounds) return
    reserved = reserved ? {
      before: Math.min(reserved.before, bounds.before),
      after: Math.min(reserved.after, bounds.after),
      depth: Math.max(reserved.depth, bounds.depth)
    } : bounds
  }
  // Move the origin by whole device pixels, even at fractional scales.
  function trim(space) {
    let pixels = Math.max(0, Math.floor(space))
    while (pixels > 0 && !Number.isInteger(pixels * dockWindow.pixelScale)) --pixels
    return pixels
  }
  // A fractional buffer extent is rounded by the compositor. Changing
  // it would stretch the same rounding error over fewer pixels.
  readonly property int cut: reserved && Number.isInteger(depth * dockWindow.pixelScale) ? trim(depth - reserved.depth) : 0
  readonly property bool trimEnds: !!reserved && Number.isInteger(span * dockWindow.pixelScale)
  readonly property int before: trimEnds ? trim(reserved.before) : 0
  readonly property int after: trimEnds ? trim(reserved.after) : 0
  margins.left: vertical ? 0 : before
  margins.right: vertical ? 0 : after
  margins.top: vertical ? before : 0
  margins.bottom: vertical ? after : 0
  readonly property int cutX: vertical ? (dockWindow.leading ? 0 : cut) : margins.left
  readonly property int cutY: vertical ? margins.top : (dockWindow.leading ? 0 : cut)

  // The layer stays mapped for two seconds after the last popup closes.
  // Clear its blur with the last frame so Hyprland doesn't keep blurring
  // an empty surface while the next popup is trying to draw.
  BackgroundEffect.blurRegion: dock.theme.blur && dockWindow.overlayWanted ? popupBlur : null
  // Hyprland's ignore_alpha follows the actual artwork, including the
  // moving folder fan, preview corners and dragged icons outside the mask.
  Region { id: popupBlur; width: overlay.width; height: overlay.height }

  mask: Region {
    item: contextMenu.item
    Region { item: preview.item && preview.item.visible ? preview.item : null }
    Region { item: folder.item && folder.item.visible && !quickLook.solo ? folder.item : null }
    Region { item: quickLook.item && quickLook.item.visible ? quickLook.item : null }
    Region { item: overflow.visible ? overflow.item : null }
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
      readonly property var folder: overlay.dock.config.folders[w.pickup?.folder]
      pixels: w.pixels
      width: w.iconSize
      height: w.iconSize
      source: folder ? overlay.dock.files.folderIcon(folder.icon) : w.pickup?.key ? overlay.dock.iconFor(w.pickup.key) : ""
      // Let go now and it leaves the dock.
      opacity: w.dropsOff ? 0.4 : 0.9
      scale: w.dropsOff ? 0.82 : 1
      Behavior on scale { NumberAnimation { duration: overlay.dock.duration(140); easing.type: Easing.OutCubic } }
    }
  }

  // ---- a workspace's preview ----------------------------------------------------

  Loader {
    id: preview
    active: overlay.dockWindow.previewOpen
    z: 5
    sourceComponent: Preview {
      id: picture
      dockWindow: overlay.dockWindow
      section: overlay.dockWindow.previewSection
      maxWidth: overlay.roomWidth
      maxHeight: overlay.roomHeight
      readonly property point at: section ? overlay.placement(picture, section, undefined,
        dockWindow.bodyStart + dockWindow.stripStart(section) + section.openLength / 2) : Qt.point(0, 0)
      x: at.x - overlay.cutX
      y: at.y - overlay.cutY
    }
  }

  // ---- an open folder, and Quick Look beside it -----------------------------------

  Loader {
    id: folder
    // It stays loaded between one folder and the next.
    property bool used: false
    readonly property bool open: overlay.dockWindow.folderOpen
    onOpenChanged: if (open) used = true
    active: open || used
    z: 6
    sourceComponent: FolderPopup {
      id: popup
      dockWindow: overlay.dockWindow
      preview: quickLook.item
      folderItem: overlay.dockWindow.openFolderItem
      maxWidth: overlay.roomWidth
      maxHeight: overlay.roomHeight
      readonly property point at: overlay.placement(popup, folderItem, overlay.vertical ? height / 2 : anchorX)
      x: at.x - overlay.cutX
      y: at.y - overlay.cutY
    }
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
    const best = sides.reduce(function(best, side) { return score(side) > score(best) ? side : best })
    // The caption and padding alone can fill the strip beside a large
    // folder. Use the same space as the folder until Quick Look closes.
    if (best.width < Look.px(160) || best.height < Look.px(144))
      return { edge: "center", width: Math.min(roomWidth, Look.px(600)), height: Math.min(roomHeight, Look.px(480)) }
    return best
  }
  Loader {
    id: quickLook
    readonly property Item popup: folder.item
    readonly property bool solo: overlay.lookRoom?.edge === "center"
    active: !!popup && popup.visible && !!popup.lookEntry
    z: 7
    sourceComponent: QuickLook {
      files: overlay.dock.files
      solo: quickLook.solo
      onDismissed: if (quickLook.popup) quickLook.popup.lookEntry = null
      maxW: overlay.lookRoom ? Math.min(900, overlay.lookRoom.width) : 0
      maxH: overlay.lookRoom ? overlay.lookRoom.height : 0
      entry: quickLook.popup && quickLook.popup.visible ? quickLook.popup.lookEntry : null
      readonly property point at: {
        const f = quickLook.popup, side = overlay.lookRoom
        if (!f || !side) return Qt.point(0, 0)
        if (solo) return Qt.point(Math.round(overlay.minX + (overlay.roomWidth - width) / 2),
          Math.round(overlay.minY + (overlay.roomHeight - height) / 2))
        const left = side.edge === "left" ? f.x - width - overlay.gap
          : side.edge === "right" ? f.x + f.width + overlay.gap : f.x + f.anchorX - width / 2
        const top = side.edge === "top" ? f.y - height - overlay.gap
          : side.edge === "bottom" ? f.y + f.height + overlay.gap : f.y + (f.height - height) / 2
        return Qt.point(Math.max(overlay.minX, Math.min(overlay.maxX - width, Math.round(left))),
          Math.max(overlay.minY, Math.min(overlay.maxY - height, Math.round(top))))
      }
      x: at.x
      y: at.y
    }
  }

  // ---- menus ----------------------------------------------------------------------

  Loader {
    id: overflow
    active: overlay.menus.overflowOpen
    visible: active && !overlay.menus.contextOpen
    focus: visible
    z: 8
    sourceComponent: OverflowMenu {
      id: list
      dockWindow: overlay.dockWindow
      maxWidth: overlay.roomWidth
      maxHeight: overlay.roomHeight
      readonly property point at: overlay.placement(list, menus.listAnchor,
        list.allItems ? undefined : dockWindow.lengthOf(list) - dockWindow.lengthOf(dockWindow.overflowButton) / 2)
      x: at.x - overlay.cutX
      y: at.y - overlay.cutY
    }
  }

  Loader {
    id: contextMenu
    active: overlay.menus.contextOpen
    z: 8
    sourceComponent: ContextMenu {
      id: menu
      dockWindow: overlay.dockWindow
      maxWidth: overlay.roomWidth
      maxHeight: overlay.roomHeight
      readonly property point at: overlay.placement(menu, overlay.menus.anchor)
      x: at.x - overlay.cutX
      y: at.y - overlay.cutY
    }
    // The folder it opened over gets the keys back.
    onActiveChanged: if (!active && folder.item && folder.item.visible) folder.forceActiveFocus()
  }

  // ---- the welcome card -----------------------------------------------------------

  Loader {
    id: welcome
    active: overlay.dockWindow.welcomeOpen
    z: 9
    sourceComponent: Welcome {
      id: card
      dockWindow: overlay.dockWindow
      maxWidth: overlay.roomWidth
      maxHeight: overlay.roomHeight
      readonly property var button: dockWindow.appsButton
      readonly property point at: button.visible
        ? overlay.placement(card, button, Math.max(dockWindow.lengthOf(button) / 2, Math.round(24 * Style.fontScale)))
        : overlay.placement(card, dockWindow.bodyItem, 0, dockWindow.bodyStart)
      x: at.x
      y: at.y
      anchorOffset: {
        const w = dockWindow
        const target = w.startInset + (button.visible ? w.itemCenter(button) : w.bodyStart + w.fit.edge + w.cellSize / 2)
        return target - (overlay.vertical ? y : x)
      }
    }
  }
}
