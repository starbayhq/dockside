import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import "../core/Config.js" as Config
import "../core/Fit.js" as Fit
import "../core/Previews.js" as Previews
import "../core/Windows.js" as Windows
import "../core/Workspaces.js" as Workspaces

// One display's dock: the card with its icons and the name next to the one
// under the pointer. Everything that opens from it (menus, previews, folders)
// is in a window of its own, ui/Overlay.qml, which is there only while needed.
PanelWindow {
  id: window

  property var dock: null

  // ---- which way is up --------------------------------------------------------

  // Everything is laid out along the dock's edge ("along") and measured from the
  // edge inward ("across"), so one layout serves all four.
  readonly property string position: dock.position
  readonly property bool vertical: position === "left" || position === "right"
  readonly property bool leading: position === "left" || position === "top"
  readonly property int inward: leading ? 1 : -1
  readonly property int inwardX: vertical ? inward : 0
  readonly property int inwardY: vertical ? 0 : inward
  readonly property int popOrigin: vertical ? (leading ? Item.Left : Item.Right) : (leading ? Item.Top : Item.Bottom)
  function along(p) { return vertical ? p.y : p.x }
  function across(p) { return vertical ? p.x : p.y }
  function lengthOf(item) { return vertical ? item.height : item.width }
  function pointAt(along, across) { return vertical ? Qt.point(across, along) : Qt.point(along, across) }

  // Resizing across can happen in the middle of a refit, so listen only to the
  // dimension along the edge.
  property int panelLength: 0
  onWidthChanged: if (ready && !vertical) panelLength = width
  onHeightChanged: if (ready && vertical) panelLength = height
  // Until the compositor sends the new span, the other dimension is still
  // the old thickness. Fitting to it would unload every visible stack.
  onVerticalChanged: if (ready) panelLength = screen ? lengthOf(screen) : lengthOf(window)
  readonly property int panelDepth: vertical ? width : height
  readonly property int screenDepth: screen ? (vertical ? screen.width : screen.height) : 1080

  onPositionChanged: if (ready) {
    resetInteraction()
    anchorItem = null
    centering = 1
    lastDwell = -100
    openItems = []
    hotKey = ""
    heldSlotSize = 0
    // Show it at its new edge for a moment, even under a window.
    revealed = !obscured
    if (autohide === "smart") zoneSettle.restart()
  }

  // ---- the display --------------------------------------------------------------

  readonly property var monitor: screen
    ? Hyprland.monitors.values.find(function(m) { return m && m.name === window.screen.name }) || null : null
  readonly property int monitorWs: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
  readonly property var report: monitor ? monitor.lastIpcObject : null
  readonly property real pixelScale: devicePixelRatio > 0 ? devicePixelRatio : monitor && monitor.scale > 0 ? monitor.scale : 1
  readonly property var area: monitor ? Previews.monitorArea({
    x: monitor.x, y: monitor.y, width: monitor.width, height: monitor.height, scale: monitor.scale,
    transform: report ? report.transform || 0 : 0
  }) : null
  // Turning, scaling or moving an output changes the Wayland screen
  // before Hyprland's cached monitor and window coordinates catch up.
  Connections {
    target: window.screen
    function onGeometryChanged() {
      if (window.ready && window.canCancelDrag) window.cancelGesture()
      Qt.callLater(Hyprland.refreshMonitors)
      Qt.callLater(Hyprland.refreshToplevels)
    }
  }

  readonly property string barEdge: dock.barEdge
  onBarEdgeChanged: if (ready) {
    if (menuOpen) menus.close()
    if (appsButton.moveEdge === barEdge) appsButton.moveEdge = ""
  }
  readonly property int barSize: dock.bar && screen ? (dock.bar.barSizes?.[screen.name] || dock.bar.barSize || 0) : 0
  // Hyprland may shorten this window at the bar. Overlay placement uses
  // coordinates along the full display.
  readonly property int startInset: {
    if (!screen || barEdge === (vertical ? "bottom" : "right")) return 0
    const barFirst = barEdge === (vertical ? "top" : "left")
    const inset = barFirst && barSize ? barSize : report?.reserved?.[vertical ? 1 : 0] || 0
    return Math.max(0, Math.min(lengthOf(screen) - panelLength, inset))
  }
  readonly property int screenX: vertical ? (leading ? 0 : screenDepth - width) : startInset
  readonly property int screenY: vertical ? startInset : (leading ? 0 : screenDepth - height)
  // The first panel to reserve space gets the whole edge. Keep the row
  // clear of the bar either way, without subtracting a reservation twice.
  function barStart(upright) { return barEdge === (upright ? "top" : "left") ? barSize : 0 }
  function edgeLength(upright) {
    if (!screen) return panelLength
    const end = barEdge === (upright ? "bottom" : "right") ? barSize : 0
    return Math.max(1, (upright ? screen.height : screen.width) - barStart(upright) - end)
  }
  readonly property int availableLength: Math.min(panelLength || Infinity, edgeLength(vertical))
  readonly property int rowOffset: Math.max(0, barStart(vertical) - startInset)
  // A bar can push the row sideways without moving the pointer.
  onAvailableLengthChanged: if (ready && canCancelDrag) cancelGesture()
  onRowOffsetChanged: if (ready && canCancelDrag) cancelGesture()
  onStartInsetChanged: if (ready && canCancelDrag) cancelGesture()

  // Its report is often incomplete at startup, so only an explicit "off" counts.
  readonly property bool outputOff: report?.dpmsStatus === false || report?.disabled === true
  readonly property bool fullscreen: dock.places.some(p => p.fullscreen && Windows.visibleOn(p, monitorWs, monitor))
  // Nothing of the dock may show or take the pointer.
  readonly property bool suppressed: outputOff || fullscreen || Windows.scratchpadOpen(monitor)
  readonly property bool obscured: dock.sessionLocked || suppressed
  onObscuredChanged: if (obscured) resetInteraction()
  function resetInteraction() {
    closePreview()
    stackExpanded = false
    revealTimer.stop()
    hovered = null
    revealed = false
    files.clear()
    gridPoint = null
    draggingOut = false
    menus.close()
    closeFolder()
    cancelGesture()
  }

  // ---- sizes ----------------------------------------------------------------------

  readonly property var spacing: Fit.spacing(dock.config.density, Style.spacing.sm, Style.spacing.md)
  readonly property bool bare: !Config.hasBackground(dock.config)
  readonly property int gap: spacing.gap
  readonly property int requestedSize: Math.round(dock.config.iconSize * Style.fontScale)
  readonly property int iconSize: fit.size
  readonly property int inset: fit.inset
  readonly property int indicatorMargin: Math.max(1, Math.round(inset / 3))
  // The marks need 2px of clearance. Icons fill at most 90% of their box, so
  // their own margin counts, and they rise only when that is not enough.
  readonly property int iconOffset: Math.max(0, indicatorMargin + spacing.dot + 2 - inset - Math.round(iconSize * 0.05))
  readonly property int iconOffsetX: iconOffset * inwardX
  readonly property int iconOffsetY: iconOffset * inwardY
  // An icon's room across the dock and along it.
  readonly property int slotSize: fit.slot
  readonly property int cellSize: fit.cell
  // A refit often just opens one workspace and folds another. Keep the
  // measurements that every section and stack reads independent of its rows.
  readonly property int fitGap: fit.gap
  readonly property int fitEdge: fit.edge
  readonly property int visiblePins: fit.pins
  readonly property int visibleFolders: fit.folders
  readonly property bool overflowing: fit.overflow
  readonly property int cellSide: fit.side
  readonly property int labelSize: fit.font
  readonly property var metrics: ({ size: iconSize, side: cellSide, cell: cellSize, gap: fitGap })
  readonly property int cellWidth: vertical ? slotSize : cellSize
  readonly property int cellHeight: vertical ? cellSize : slotSize
  readonly property int dockThickness: Math.max(slotSize, heldSlotSize) + gap * 2
  readonly property int edgeGap: Math.max(4, Style.spacing.md - 1)
  readonly property int dockExtent: dockThickness + edgeGap
  readonly property real previewWidth: (screen ? screen.width : width) * 0.45
  readonly property int previewPad: Look.px(8) + Border.top(Look.borderSpec)
  readonly property int previewHeight: Math.round(200 * Style.fontScale)
  // Names beside a vertical dock need room for a line of text. Both stay within
  // a display smaller than that.
  readonly property int tipRoom: Math.max(0, Math.min(screenDepth - dockExtent, vertical
    ? Math.round(320 * Style.fontScale) : Math.max(48, Math.round(requestedSize * 1.6))))
  // Keep the panel stable through a hover. A lifted workspace or a file
  // dragged in from outside can need more room than the dock's own names.
  // A bouncing icon can also be lifted, with a pulsing badge above it.
  // Their maximum travel is 35%, 18% and 19% of the full icon size.
  readonly property int artRoom: Math.ceil(requestedSize * 0.72)
  // Even opening every stack at once cannot expose the overflow button
  // if the uncompressed rows fit. Keep its allowance under layout pressure.
  readonly property bool mayOverflow: fit.level > 0 || fit.expandedWidth > availableLength
  readonly property int panelRoom: {
    if (workspaceDrag.source || (vertical && (files.active || minimized.length || dragWindows))) return tipRoom
    const names = vertical ? tip.nameWidth : Look.px(26)
    const allNames = vertical ? Math.max(names, tip.overflowWidth) : names
    const fractional = !Number.isInteger(pixelScale)
    const inset = fractional ? gap + Math.ceil(requestedSize * 0.8) : artRoom
    const full = Math.min(tipRoom, Math.max(inset, gap + allNames))
    let needed = Math.max(artRoom, gap + names)
    if (vertical) {
      if (mayOverflow || needed >= full) return full
      // Allocate the surface in whole cells. A slightly longer name can
      // then fit without a resize or a cancelled hover on the right edge.
      needed = Math.ceil((dockExtent + needed) / cellSize) * cellSize - dockExtent
    }

    // Trim only whole device pixels so the app grid keeps the same origin.
    while (needed < full && fractional && !Number.isInteger((full - needed) * pixelScale)) ++needed
    return Math.min(full, needed)
  }
  readonly property int popupRoom: Math.max(0, Math.min(screenDepth - dockExtent, vertical
    ? Math.max(Math.round(720 * Style.fontScale), Math.round(screenDepth * 0.72))
    : Math.max(Style.spacing.popupRowHeight * 20, previewHeight + Style.spacing.md * 2 + gap,
               Math.round(screenDepth * 0.62))))

  readonly property alias pixels: pixels
  Pixels {
    id: pixels
    pixelScale: window.pixelScale
    // One dock reads the wallpaper for all of them.
    wallpaper: window.dock.dockWindows[0] === window && window.screen
      ? { url: window.dock.theme.wallpaper, width: window.screen.width, height: window.screen.height, edge: window.position } : null
    onSampled: function(url, tone) { window.dock.theme.sampled(url, tone) }
  }

  // ---- the window -------------------------------------------------------------------

  color: "transparent"
  WlrLayershell.namespace: "dockside"
  WlrLayershell.layer: WlrLayer.Top
  // Escape belongs to the drag, not the app behind it. Give focus back
  // on release, even while a workspace is still sliding into place.
  readonly property bool canCancelDrag: !obscured && (iconDragging || workspaceDrag.held || appsButton.moving)
  onCanCancelDragChanged: {
    heldMembers = canCancelDrag && !dragWindows ? workspaceMembers() : ""
    if (canCancelDrag) dock.dismissLauncher()
  }
  WlrLayershell.keyboardFocus: canCancelDrag ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }
  implicitWidth: vertical ? dockExtent + panelRoom : 0
  implicitHeight: vertical ? 0 : dockExtent + panelRoom
  exclusionMode: ExclusionMode.Normal
  // Keep tiled windows in place across a lock, but leave no empty strip
  // when the last item has gone.
  readonly property bool hasItems: fit.width > fitEdge * 2
  // A settings reload can remove the last button while its menu has
  // the keyboard. Wait for the other rows in the same reload to settle.
  onHasItemsChanged: if (ready && !hasItems) Qt.callLater(window.dismissIfEmpty)
  function dismissIfEmpty() { if (ready && !hasItems) resetInteraction() }
  exclusiveZone: !hasItems || suppressed || autohide !== "off" ? 0 : dockExtent

  mask: Region {
    item: window.obscured || !window.hasItems ? null : window.shown ? body : revealStrip
    Region { item: !window.obscured && window.dragging ? window.contentItem : null }
    // A dock that hides keeps its edge while out, or a pointer sliding along the
    // screen's edge would drop it and call it straight back.
    Region { item: window.shown && window.covered ? revealStrip : null }
  }

  // Blur only behind the card, or behind the current workspace without one.
  readonly property Item activeHighlight: {
    if (!bare || !shown || workspaceDrag.source) return null
    for (var i = 0; i < sectionRepeater.count; i++) {
      var section = sectionRepeater.itemAt(i)
      if (section && section.standalone) return section.highlight
    }
    return null
  }
  BackgroundEffect.blurRegion: activeHighlight ? highlightBlur : dock.theme.blur && body.visible ? dockBlur : null
  Region {
    id: dockBlur
    // Hyprland's ignore_alpha follows the rounded corners. A second curve in
    // whole pixels would cut bright steps into them at fractional scales.
    x: body.x
    y: body.y
    width: body.width
    height: body.height
  }
  Region {
    id: highlightBlur
    // Region.item misses it when the dock around the item moves.
    readonly property Item card: window.activeHighlight
    x: card && card.parent ? body.x + strip.x + sectionsRow.x + card.parent.x + card.x : 0
    y: card && card.parent ? body.y + strip.y + sectionsRow.y + card.parent.y + card.y : 0
    width: card ? card.width : 0
    height: card ? card.height : 0
    radius: card ? Math.min(card.radius, width / 2, height / 2) : 0
  }

  // ---- hiding -------------------------------------------------------------------------

  // "always" hides it until the pointer rests on its edge, "smart" only while a
  // window on this display reaches under it.
  readonly property string autohide: dock.config.autohide
  function coveredAt(length, extent) {
    if (!area || monitorWs < 1) return false
    const space = Windows.edgeClearance(dock.places, area, position, extent + gap,
      startInset + rowOffset + availableLength / 2, monitorWs, monitor)
    if (space < length / 2 + gap) return true
    // When a tile is replaced while tucked away, its successor can be
    // mapped before its bounds arrive. Don't flash the dock in between.
    return dock.placingWindows && dock.windows.some(w => w.ws === window.monitorWs && !w.pid)
  }
  readonly property bool covered: autohide === "always"
    || (autohide === "smart" && (deferRows || coveredAt(fit.width, dockExtent)))
  property bool revealed: false
  readonly property bool busy: files.active || gridSlot >= 0 || menuOpen || previewOpen || folderOpen || dragging || bodyHover.hovered || welcomeOpen
  readonly property bool shown: hasItems && !obscured && (!covered || revealed || busy)
  function updateHide() {
    if (revealed && !busy && !edgeHover.hovered && !edgeDrop.containsDrag) hideTimer.restart()
    else hideTimer.stop()
  }
  onBusyChanged: updateHide()
  onRevealedChanged: updateHide()
  Timer { id: hideTimer; interval: 600; onTriggered: window.revealed = false }
  // Passing over the edge is not resting on it.
  Timer { id: revealTimer; interval: 150; onTriggered: window.revealed = true }
  // Windows grow into the room the dock gives up, and Hyprland doesn't say so.
  onExclusiveZoneChanged: if (autohide === "smart") zoneSettle.restart()
  Timer { id: zoneSettle; interval: 400; onTriggered: Hyprland.refreshToplevels() }

  Item {
    id: revealStrip
    readonly property int depth: window.shown && window.covered ? window.edgeGap : 3
    x: window.position === "right" ? parent.width - width : 0
    y: window.position === "bottom" ? parent.height - height : 0
    width: window.vertical ? depth : parent.width
    height: window.vertical ? parent.height : depth
    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) revealTimer.restart(); else revealTimer.stop()
        window.updateHide()
      }
    }
    // A drag from another app can stay at the edge without normal
    // pointer hover events. Start the grace period only once it leaves.
    DropArea {
      id: edgeDrop
      anchors.fill: parent
      onEntered: window.revealed = true
      onContainsDragChanged: window.updateHide()
    }
  }

  // ---- what it shows ------------------------------------------------------------------

  // Each display has its own ten of Omarchy's workspaces.
  readonly property int block: Workspaces.monitorBlock(dock.spaces.blocks, screen ? screen.name : "", monitorWs)
  // A visiting workspace can share a number with a local one. Keep
  // Omarchy's slot number, bracket the visitor and use its full ID to focus.
  function localWorkspace(ws) { return Workspaces.spaceBlock(ws) === block }
  function workspaceLabel(ws) {
    const slot = Workspaces.spaceSlot(ws)
    return localWorkspace(ws) ? String(slot) : "[" + slot + "]"
  }
  function workspaceName(ws) {
    const slot = I18n.formatNumber(Workspaces.spaceSlot(ws))
    return localWorkspace(ws) ? dock.t("overflow.workspace", slot) : dock.t("overflow.visiting", slot)
  }
  function goTo(ws) {
    return dock.goTo(ws, screen && localWorkspace(ws) ? screen.name : "")
  }
  // The last result, so that what stayed the same keeps its objects.
  readonly property var last: ({ groups: [], sections: [] })
  readonly property var groups: deferRows && !dock.pins.length ? last.groups
    : (last.groups = dock.sectionsFor(block, screen ? screen.name : "", -1, last.groups))
  // While tucked away, keep pins and window ownership current, but don't
  // lay out or redraw workspace rows until the dock comes back. With no
  // apps button the rows may be what gives the dock a reveal strip.
  // A refit can shorten the row or make it thinner. Use a lower bound
  // in both directions, independent of the layout we might skip.
  readonly property bool deferRows: {
    if (autohide === "off" || revealed || busy || dock.config.menuButton === "hidden"
        || dock.spaces.reordering || dock.settingsOpen || dock.gridOpen) return false
    if (autohide === "always") return true
    const size = Fit.minimumSize(requestedSize, Style.fontScale)
    return coveredAt(Math.min(size, availableLength), size + gap * 2 + edgeGap)
  }
  readonly property var sections: deferRows ? last.sections
    : (last.sections = Workspaces.withActive(groups, monitorWs, last.sections, block)
      || dock.sectionsFor(block, screen ? screen.name : "", monitorWs, last.sections))
  // Switching between occupied workspaces leaves the set of layout files
  // alone. Only an extra workspace number needs the active list instead.
  readonly property var layoutRows: !deferRows && sections.length === groups.length ? groups : sections
  readonly property var sectionsById: {
    var map = {}
    sections.forEach(function(s) { map[s.id] = s })
    return map
  }
  // A new window can interrupt the grab and send a synthetic release.
  // Don't remove a shortcut or move the dock or a whole workspace on
  // that release. Ignore title and focus updates.
  property string heldMembers: ""
  function workspaceMembers() {
    return JSON.stringify(sections.map(s => [s.id, s.items.map(app => app.windows.map(w => w.address))]))
  }
  onSectionsByIdChanged: {
    if (!canCancelDrag) return
    if ((workspaceDrag.held || dropsOff || appsButton.moving) && workspaceMembers() !== heldMembers) cancelGesture()
    // A frozen plan can still lose a cell. Don't let the next workspace
    // or the + button slide into the place the user aimed for.
    else if (dragWindows && fit.ids.some(key => {
      const section = sectionsById[key]
      return !section || section.items.length < fit.rows[key].count
    })) cancelDrag()
  }

  KeyedModel { id: sectionKeys }
  // One that opens or closes grows and shrinks (ui/Section.qml), and stays in the
  // row until it has gone.
  readonly property bool animateSections: ready && shown && visibleExtent > 0 && animateFold && dock.animates
  function syncSections() {
    if (!dock.spaces.reordering) sectionKeys.sync(Workspaces.withLeaving(animateSections ? sectionsInRow() : [], fit.ids))
  }
  // Those with a place in the plan, and those still shrinking.
  function sectionsInRow() {
    var keys = []
    for (var i = 0; i < sectionKeys.count; i++) {
      var key = sectionKeys.get(i).key, section = sectionRepeater.itemAt(i)
      if (fit.rows[key] || section && section.presence > 0) keys.push(key)
    }
    return keys
  }
  // Those that have shrunk away, or with `now` also those on the way.
  function dropLeaving(now) {
    if (dock.spaces.reordering) return
    sectionKeys.sync(sectionsInRow().filter(function(key) { return !now || !!window.fit.rows[key] }))
  }

  // A whole workspace moves: keep showing the old numbers until Hyprland has
  // reported all of the new ones.
  Connections {
    target: window.dock.spaces
    function onStarted() {
      for (var i = 0; i < sectionRepeater.count; i++) {
        var item = sectionRepeater.itemAt(i)
        item.held = { section: item.section, layout: item.layout }
      }
    }
    function onFinished(path) {
      if (path.length) {
        var ids = []
        for (var i = 0; i < sectionKeys.count; i++) ids.push(Number(sectionKeys.get(i).key))
        var from = ids.indexOf(path[0]), to = ids.indexOf(path[path.length - 1])
        if (from >= 0 && to >= 0) {
          sectionKeys.move(from, to, 1)
          for (var j = Math.min(from, to); j <= Math.max(from, to); j++)
            sectionKeys.setProperty(j, "key", String(ids[j]))
        }
        workspaceDrag.landed()
      } else if (workspaceDrag.source) workspaceDrag.cancel()
      for (var k = 0; k < sectionRepeater.count; k++) sectionRepeater.itemAt(k).held = null
      window.syncSections()
    }
  }

  // Minimized windows, one that was restored or closed until it has shrunk away
  // (leaving), when its tile lets go of it (forgetMinimized).
  ListModel { id: minimizedKeys }
  property var minimizedByKey: ({})
  readonly property var minimized: dock.minimizedWindows
  onMinimizedChanged: if (ready) syncMinimized()
  function syncMinimized() {
    var list = minimized
    if (!list.length && !minimizedKeys.count) return
    var map = Object.assign({}, minimizedByKey), keys = new Set()
    list.forEach(function(w, i) {
      var key = w.address || "window " + i
      keys.add(key)
      map[key] = w
    })
    minimizedByKey = map
    var hidden = []
    for (var j = 0; j < minimizedKeys.count; j++) {
      var row = minimizedKeys.get(j), gone = !keys.delete(row.key)
      if (gone && !row.leaving) stackExpanded = false
      if (row.leaving !== gone) minimizedKeys.setProperty(j, "leaving", gone)
      if (gone && (j >= fit.rows.minimized.count || !minimizedLoader.item || obscured)) hidden.push(row.key)
    }
    keys.forEach(function(k) { minimizedKeys.append({ key: k, leaving: false }) })
    // Not while the model is still telling its tiles about this change.
    if (hidden.length) Qt.callLater(function() { if (window) hidden.forEach(window.forgetMinimized) })
    // A tile leaves, usually for an icon that grows at the same pace. Hold the
    // dock itself: holding the tiles would push all the rest aside.
    if (minimizedKeys.count > list.length && anchorItem === minimizedLoader) {
      releaseAnchor(minimizedLoader)
      if (list.length) toCenter.stop()
    }
  }
  function forgetMinimized(key) {
    for (var i = 0; i < minimizedKeys.count; i++) {
      if (minimizedKeys.get(i).key !== key || !minimizedKeys.get(i).leaving) continue
      minimizedKeys.remove(i)
      var map = Object.assign({}, minimizedByKey)
      delete map[key]
      minimizedByKey = map
      return
    }
  }
  function minimizedAt(index) {
    var row = index >= 0 && index < minimizedKeys.count ? minimizedKeys.get(index) : null
    return row && !row.leaving ? minimizedByKey[row.key] : null
  }

  // Opening an empty workspace or trading active rows leaves pin ownership
  // alone. Only a workspace visiting from another block can add more apps.
  readonly property bool visiting: !deferRows && monitorWs > 0 && Workspaces.spaceBlock(monitorWs) !== block
  readonly property var pins: {
    if (!dock.pins.length) return dock.pins
    const keys = Workspaces.atFront(dock.pins, visiting ? sections : groups, minimized)
    return last.pins = Workspaces.reuse(last.pins || [], keys)
  }

  Component.onCompleted: {
    syncMinimized()
    panelLength = lengthOf(window)
    ready = true
    updateFit()
  }
  property bool ready: false
  Component.onDestruction: ready = false

  // ---- fitting it in ------------------------------------------------------------------

  // The widest a number can be, in bold, measured apart from the size being
  // solved for: focusing a workspace must not cost its neighbors a pixel.
  FontMetrics { id: digits; font.family: Look.fontFamily; font.pixelSize: 100; font.bold: true }
  readonly property var digitWidths: {
    // Invalidate the cached measurements when the theme changes fonts.
    var family = digits.font.family
    return []
  }
  readonly property var fitInput: layoutInput(vertical, availableLength, openItems, stackExpanded)
  function layoutInput(upright, room, opened, expanded) {
    var c = dock.config, widths = digitWidths
    return {
      available: room,
      vertical: upright,
      size: requestedSize, scale: Style.fontScale, md: spacing.inset, side: spacing.side, sm: gap, xs: Style.spacing.xs,
      hot: expanded ? "minimized" : opened.includes(hotKey) ? hotKey : "",
      sections: sections.map(function(s) {
        var key = String(s.id), count = s.items.length, visit = opened.indexOf(key)
        var number = window.workspaceLabel(s.id)
        if (widths[number] === undefined) widths[number] = digits.advanceWidth(String(number)) / 100
        return { key: key, count: count, visit: visit, active: s.active, digits: widths[number],
          folded: c.collapse && !s.active && (count > 1 || c.collapseSingle) && visit < 0 }
      }),
      button: c.menuButton !== "hidden", pins: pins.length, folders: c.folders.length,
      minimized: Windows.minimizedGroup(minimizedKeys.count, expanded ? opened.length : opened.indexOf("minimized"), minimized.length)
    }
  }
  // Moving to a new edge also folds any rows held open by hover.
  function movedFit(upright, room) {
    if (upright === vertical && !openItems.length && !stackExpanded) return fit
    return Fit.plan(layoutInput(upright, room, [], false), fit)
  }
  property var fit: Fit.plan(fitInput)
  property bool plannedVertical: false
  property int heldSlotSize: 0
  readonly property bool fitFrozen: dragging || dock.spaces.reordering || files.active || draggingOut
  // A Behavior that is turned off still finishes the animation it is in, so take
  // the final width at once where there is no room to spare.
  property bool snapFit: false
  readonly property bool animateFold: !snapFit && !fitFrozen
  function updateFit() {
    if (!ready || fitFrozen) return
    plannedVertical = vertical
    var input = fitInput, next = Fit.refit(input, last.fitInput, fit)
    last.fitInput = input
    if (next === fit) return
    snapFit = fit.level > 0 || !Fit.animationFits(input, next)
    var sync = next.ids !== fit.ids || sectionKeys.count !== next.ids.length
    fit = next
    if (sync) syncSections()
    if (!next.overflow && menus.listAnchor === more) menus.close()
  }
  onFitInputChanged: {
    // Let both dimensions settle when the dock turns, or fitting to the old
    // thickness would feed a resize back into this.
    if (plannedVertical !== vertical) Qt.callLater(window.updateFit)
    else updateFit()
  }
  onFitFrozenChanged: if (!fitFrozen) updateFit()

  // ---- folding, and staying put under the pointer ---------------------------------------

  // What the pointer opened, the last one last. The one before stays open while
  // there is room.
  property var openItems: []
  property string hotKey: ""
  // A button action can expand the stack without a pointer to anchor it
  // or a later pointer exit. Release it when a window leaves the stack.
  property bool stackExpanded: false
  function keepOpen(key) { if (openItems.indexOf(key) < 0) openItems = [key].concat(openItems) }

  // Close to the screen's edge the row can still slide under a resting pointer.
  // That must not open the next one.
  property real lastDwell: -100
  readonly property bool canDwell: !fitFrozen && !menuOpen && !folderOpen
    && Math.abs(along(bodyHover.point.scenePosition) - lastDwell) >= 3
  function dwell(item) {
    lastDwell = along(bodyHover.point.scenePosition)
    holdAnchor(item)
    var key = item.key
    hotKey = key
    if (openItems[openItems.length - 1] !== key)
      openItems = openItems.filter(function(k) { return k !== key }).concat([key])
    // After an accessibility action the tray can stay open like any
    // visited row, but the pointer now gets first choice of the space.
    if (stackExpanded) {
      keepOpen("minimized")
      stackExpanded = false
    }
  }

  // While the pointer is on the dock, the item under it keeps its place on
  // screen: a section that opens or folds grows the dock around it and never
  // moves it, as browsers keep a page in place. Once the pointer is gone the
  // dock folds and slides back to the center.
  property Item anchorItem: null
  property real anchorAt: 0
  property real anchorSnap: 0
  // 0 keeps the anchor in place, 1 centers the dock, and it slides in between.
  property real centering: 1
  NumberAnimation on centering {
    id: toCenter
    running: false
    to: 1
    duration: window.dock.duration(220)
    easing.type: Easing.OutCubic
  }
  function holdAnchor(item) {
    const start = body.start
    toCenter.stop()
    // Where the dock stays if the item itself goes away.
    anchorSnap = start
    anchorAt = start + stripStart(item)
    anchorItem = item
    centering = 0
  }
  // The held item is going away: slide from here instead of jumping.
  function releaseAnchor(item) {
    if (anchorItem !== item) return
    anchorSnap = body.start
    anchorItem = null
    centering = 0
    toCenter.restart()
  }
  // Where an item of the strip, or of a row in it, starts in the body. One that
  // is just going away has no row any more.
  function stripStart(item) {
    const row = item.parent
    if (vertical) return strip.y + item.y + (row && row !== strip ? row.y : 0)
    return strip.x + item.x + (row && row !== strip ? row.x : 0)
  }
  function pickAnchor(p) {
    // Nor while a tile leaves: syncMinimized holds the dock until it is gone.
    if (workspaceDrag.source || minimizedKeys.count > minimized.length) return
    const at = along(p)
    if (anchorItem && centering === 0 && anchorItem.visible) {
      const start = stripStart(anchorItem)
      if (at >= start && at < start + lengthOf(anchorItem)) return
    }
    function hit(row, start) {
      const local = pointAt(at - start, slotSize / 2)
      return row.childAt(local.x, local.y)
    }
    var item = hit(strip, along(strip))
    if (item === sectionsRow) item = hit(sectionsRow, stripStart(sectionsRow))
    if (item && (item !== anchorItem || centering > 0)) holdAnchor(item)
  }

  // The pointer is on the dock, or on something it opened.
  readonly property bool engaged: bodyHover.hovered || previewOpen || menuOpen || folderOpen || dragging || files.active
  onEngagedChanged: {
    settle.stop()
    if (!engaged) { stackExpanded = false; lastDwell = -100; settle.restart(); return }
    // Back in the middle of the slide: stop where the dock is. Its thickness
    // stays, or it would shrink from under the files dragged onto it.
    heldSlotSize = files.active ? Math.max(heldSlotSize, slotSize) : slotSize
    if (anchorItem && centering > 0) holdAnchor(anchorItem)
  }
  Timer {
    id: settle
    interval: 350
    onTriggered: {
      // The center of a shrinking row moves with every frame, so slide from
      // where it is to the center of the finished one.
      window.anchorSnap = body.start
      window.openItems = []
      window.hotKey = ""
      window.heldSlotSize = 0
      // A click can put the pointer back on a client without having
      // displaced the dock. In that case there is no slide to draw.
      if (body.length === window.fit.width && window.anchorSnap === Math.round(body.centered)) {
        toCenter.stop()
        window.centering = 1
      } else toCenter.restart()
    }
  }

  // ---- what it opens ----------------------------------------------------------------------

  readonly property alias menus: menus
  readonly property bool menuOpen: menus.open
  onMenuOpenChanged: if (menuOpen) dock.dismissLauncher()
  Menus { id: menus; dockWindow: window }

  property Item hovered: null
  property string hoveredName: ""
  // Qt can deliver the new icon's enter before the old icon's leave.
  // Only the icon that owns the tip can dismiss it.
  function hoverIcon(item, name) { hovered = item; hoveredName = name }
  function leaveIcon(item) { if (hovered === item) hovered = null }

  // A workspace's picture: it comes up once the pointer has rested on a section
  // that isn't in front, and stays while the pointer is on either of them.
  property Item previewSection: null
  readonly property bool previewOpen: !!previewSection
  readonly property bool canPreview: dock.config.previews && !obscured
    && Previews.outputPresent(monitor, Quickshell.screens, Hyprland.monitors.values)
  onCanPreviewChanged: if (!canPreview) closePreview()
  function showPreview(section) {
    if (!canPreview || dragging || menuOpen || folderOpen || !section || section.active) return
    previewClose.stop()
    previewSection = section
  }
  function previewHovered(hovered) { if (hovered) previewClose.stop(); else previewClose.restart() }
  function closePreview() { previewClose.stop(); previewSection = null }
  Timer { id: previewClose; interval: 250; onTriggered: window.previewSection = null }

  property Item openFolderItem: null
  readonly property bool folderOpen: !!openFolderItem
  onFolderOpenChanged: if (folderOpen) dock.dismissLauncher()
  onOpenFolderItemChanged: draggingOut = false
  // A file is on its way out of the open folder.
  property bool draggingOut: false
  function folderIcon(index) { return folderLoader.item ? folderLoader.item.itemAt(index) : null }
  function toggleFolder(icon) {
    var opening = openFolderItem !== icon
    closePreview()
    hovered = null
    if (opening) icon.openNow()
    openFolderItem = opening ? icon : null
    menus.close()
  }
  function closeFolder() { openFolderItem = null }

  // Unmapping the cached overlay later can take focus away from Settings.
  // Retire it now, before the new panel grabs the keyboard.
  function dismissPopups() {
    // Taking the grab away for Settings or the grid can deliver a
    // synthetic release. It mustn't commit the item in the hand.
    if (canCancelDrag) cancelGesture()
    menus.close()
    closePreview()
    if (!draggingOut) closeFolder()
    overlayDone.stop()
  }

  function toggleMenu() {
    if (!ready || obscured || !hasItems || fitFrozen) return
    dock.settingsOpen = false
    menus.toggleOverflow(body)
  }

  readonly property bool welcomeOpen: !!dock.omarchy && dock.omarchy.welcome && !!screen && dock.omarchy.screen === screen.name
    && !obscured && !dock.settingsOpen && !menuOpen && !folderOpen && !previewOpen && !iconDragging && !files.active

  // An icon that didn't fit has its popup open from ».
  function popupAnchor(item) { return item && !item.visible && more.visible ? more : item }
  // mapToItem doesn't notice that something around the item moves.
  function itemCenter(item) {
    if (!item) return 0
    let at = lengthOf(item) / 2
    for (let p = item; p && p !== contentItem; p = p.parent) at += along(p)
    return at
  }

  readonly property bool overlayWanted: menuOpen || previewOpen || folderOpen || iconDragging || welcomeOpen
  onOverlayWantedChanged: if (overlayWanted) overlayDone.stop(); else overlayDone.restart()
  // Kept for a moment, for the next popup.
  Timer { id: overlayDone; interval: 2000 }
  Lazy {
    wanted: (window.overlayWanted || overlayDone.running) && !window.obscured
    file: Qt.resolvedUrl("Overlay.qml")
    values: ({ dockWindow: window })
    big: true
  }

  // ---- dragging an icon -----------------------------------------------------------------------

  // The app grid has the pointer and reports coordinates on this screen.
  // Use the dock's resting position even while it is sliding into view.
  // Pins can open or close even while the pointer stays still. Keep
  // the insertion line in the gap that would receive the drop now.
  property var gridPoint: null
  readonly property int gridSlot: gridPoint ? gridSlotAt(gridPoint) : -1
  readonly property real pinStart: fitEdge + (fit.button ? cellSize + fitGap : 0)
  function gridSlotAt(p) {
    if (obscured || !hasItems) return -1
    const distance = leading ? across(p) : screenDepth - across(p)
    const at = along(p) - startInset - body.start
    if (distance < 0 || distance > dockExtent + slotSize || at < -slotSize || at > body.length + slotSize) return -1
    return Math.max(0, Math.min(fit.pins, pins.length, Math.round((at - pinStart) / cellSize)))
  }

  // An app goes to another workspace with its windows, a kept app to another
  // place in its row, and that or a folder off the dock.
  property bool iconDragging: false
  readonly property bool dragging: iconDragging || !!workspaceDrag.source || appsButton.moving
  property point dragAt
  property string dragKey: ""
  property int dragWs: 0
  property var dragWindows: null
  property int dragFolder: -1
  property string dragPath: ""
  property bool dragsPin: false
  readonly property int dragPin: dragsPin ? pins.indexOf(dragKey) : -1
  // A click can reclaim a slot that's visiting another display. Dragging
  // an app or a number mustn't change anything on the other dock.
  function canDropOn(id) {
    const ws = Hyprland.workspaces.values.find(w => w && w.id === id)
    return !ws || ws.monitor === monitor
  }
  // The section to drop the app on.
  readonly property Item dropSection: {
    if (!iconDragging || dragFolder >= 0 || dragsPin) return null
    for (var i = 0; i < sectionRepeater.count; i++) {
      var section = sectionRepeater.itemAt(i)
      if (!section || !section.section || section.gone || section.ws === dragWs || !inside(section, dragAt)) continue
      return canDropOn(section.ws) ? section : null
    }
    return null
  }
  readonly property int newWorkspace: plus.item?.dropTarget ? plus.item.ws : 0
  // Let go now and it leaves the dock.
  readonly property bool dropsOff: iconDragging && (dragFolder >= 0 || dragsPin)
    && (across(dragAt) - across(body)) * inward > slotSize + (leading ? dockThickness : 0)

  function startDrag(at, key, ws, folder, windows) {
    menus.close()
    closeFolder()
    closePreview()
    hovered = null
    dragKey = key
    dragWs = ws
    dragWindows = windows || null
    dragFolder = folder
    dragPath = dock.config.folders[folder]?.path || ""
    dragAt = at
    dragsPin = ws < 0 && folder < 0
    iconDragging = true
  }
  function endDrag(at) {
    if (!iconDragging) return
    dragAt = at
    var target = dropSection?.ws || newWorkspace, off = dropsOff, folder = dragFolder, key = dragKey
    var fresh = newWorkspace > 0
    var pin = dragPin, place = pin >= 0 && pinLoader.item ? pinLoader.item.to : -1
    var sameFolder = folder >= 0 && dock.config.folders[folder]?.path === dragPath
    // Move only the windows picked up and still on that workspace. Letting
    // go can replace the target delegate as the dock refits.
    var moving = target && dragWindows ? Windows.liveWindows(dragWindows, dock.windows, key, dragWs) : []
    cancelDrag()
    if (moving.length && screen) dock.moveWindows(moving, target, screen.name, fresh)
    else if (off && sameFolder) dock.editFolder(folder, null)
    else if (off && pin >= 0) dock.togglePin(key)
    else if (place >= 0 && place !== pin) dock.movePin(key, pins[place])
  }
  function cancelDrag() {
    iconDragging = false
    dragKey = ""
    dragWindows = null
    dragFolder = -1
    dragPath = ""
    dragsPin = false
  }
  function cancelGesture() {
    cancelDrag()
    if (workspaceDrag.held) workspaceDrag.cancel()
    appsButton.moveEdge = ""
  }
  function inside(item, at) {
    if (!item || !item.visible || lengthOf(item) <= 0) return false
    var p = item.mapFromItem(contentItem, at.x, at.y)
    return along(p) >= 0 && along(p) < lengthOf(item) && across(p) >= -gap && across(p) < slotSize + gap
  }
  function folderAt(at) {
    for (var i = 0; i < fit.folders; i++) if (inside(folderIcon(i), at)) return folderIcon(i)
    return null
  }

  // ---- the card -----------------------------------------------------------------------------------

  // Keep the hit targets in their cells. Only the moving artwork
  // draws above the card, and only while the layout is at rest.
  readonly property alias artLayer: artLayer
  function settledSection() {
    if (!animateSections || !body.visible || body.length !== fit.width
        || body.edgeOffset !== edgeGap || dock.launching) return null
    // A rounded panel extent changes the sampling grid of a smaller texture.
    if (!Number.isInteger(pixelScale * 4) || !Number.isInteger(width * pixelScale)
        || !Number.isInteger(height * pixelScale)) return null
    let active = null
    for (let i = 0; i < sectionRepeater.count; ++i) {
      const section = sectionRepeater.itemAt(i)
      if (!section || section.agentState || section.changing || section.presence !== 1) return null
      if (section.active) active = section
    }
    return active
  }

  readonly property Item pulseIcon: {
    const requests = Object.values(dock.urgent)
    if (!requests.length || engaged || centering !== 1 || cellSide * 2 < iconSize * 0.1) return null
    // A steady request can still hop when its row unfolds.
    if (dock.config.attention === "bounce") {
      if (requests.length !== 1 || requests[0] !== "pulse") return null
    } else if (dock.config.attention !== "pulse" || requests.filter(state => state === "pulse").length !== 1) return null
    const icon = settledSection()?.pulseIcon()
    return icon && (icon.pulses || icon.bouncing) ? icon : null
  }
  // A 15% zoom needs 7.5% clearance at either end of the row.
  readonly property Item hoverRow: {
    if (!bodyHover.hovered || !anchorItem || menuOpen || previewOpen || folderOpen
        || toCenter.running || (dock.config.hover !== "scale" && dock.config.hover !== "lift")
        || cellSide * 2 + fitGap < iconSize * 0.075 || Object.keys(dock.urgent).length > 0) return null
    const section = settledSection()
    return section === anchorItem ? section.openRow() : null
  }

  readonly property alias stripItem: strip
  readonly property alias bodyItem: body
  readonly property real bodyStart: body.start
  readonly property alias appsButton: appsButton
  readonly property alias overflowButton: more
  readonly property alias workspaceDrag: workspaceDrag
  readonly property alias fileDrop: files
  readonly property real visibleExtent: body.edgeOffset + dockThickness

  Loader {
    id: shadowLoader
    // Cache the shadow with the card. While dragging the apps button
    // it stays independent of the card's opacity.
    parent: artLayer.target ? body : window.contentItem
    z: -1
    // An anchor to the same item can retain its old sibling offset
    // when that item becomes the parent.
    x: parent === body ? 0 : body.x
    y: parent === body ? 0 : body.y
    width: body.width
    height: body.height
    active: body.visible && window.dock.config.shadow && body.color.a > 0
    sourceComponent: Shadow { dockWindow: window; card: body }
  }

  Rectangle {
    id: body
    focus: window.canCancelDrag
    Keys.onEscapePressed: window.cancelGesture()
    readonly property real length: (window.vertical ? strip.height : strip.width) + window.fitEdge * 2
    readonly property bool returning: toCenter.running && !!window.anchorItem
    readonly property real centered: window.rowOffset + (window.availableLength - (returning ? window.fit.width : length)) / 2
    readonly property real anchored: returning ? window.anchorSnap
      : window.anchorItem && window.anchorItem.parent && window.anchorItem.visible
      ? window.anchorAt - window.stripStart(window.anchorItem) : window.anchorSnap
    readonly property real start: Math.max(window.rowOffset, Math.min(window.rowOffset + window.availableLength - length,
      Math.round(window.centering === 1 ? centered : anchored + (centered - anchored) * window.centering)))
    property real edgeOffset: window.shown ? window.edgeGap : -window.dockThickness - 2
    Behavior on edgeOffset { NumberAnimation { duration: window.dock.duration(200); easing.type: Easing.OutCubic } }
    readonly property real cross: window.leading ? edgeOffset : window.panelDepth - window.visibleExtent
    x: window.vertical ? cross : start
    y: window.vertical ? start : cross
    width: window.vertical ? window.dockThickness : length
    height: window.vertical ? length : window.dockThickness
    radius: window.dock.radius
    color: window.dock.theme.fill
    border.width: files.adds ? 2 : window.dock.config.border ? Math.max(1, Style.normalBorderWidth) : 0
    border.color: files.adds ? window.dock.ink.accent : window.dock.theme.borderColor
    antialiasing: radius > 0
    opacity: window.obscured ? 0 : appsButton.moving ? 0.55 : 1
    // There can be nothing at all to show.
    visible: !window.obscured && (window.shown || window.visibleExtent > 0) && length > window.fitEdge * 2

    HoverHandler {
      id: bodyHover
      onPointChanged: if (hovered) window.pickAnchor(point.position)
    }
    // A right click between the icons gets the settings, also without the apps
    // button.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.RightButton
      onPressed: function(event) { if (window.dragging) event.accepted = false }
      onClicked: function(event) {
        spot.x = event.x
        spot.y = event.y
        menus.openSettings(spot)
      }
      Item { id: spot; width: 1; height: 1 }
    }
    FileDrop { id: files; anchors.fill: parent; dockWindow: window }

    Rectangle {
      visible: window.gridSlot >= 0
      readonly property real at: window.pinStart + window.gridSlot * window.cellSize - 1
      x: window.vertical ? window.gap : at
      y: window.vertical ? at : window.gap
      width: window.vertical ? window.slotSize : 2
      height: window.vertical ? 2 : window.slotSize
      color: window.dock.ink.accent
      z: 2
    }

    WorkspaceDrag {
      id: workspaceDrag
      dockWindow: window
      row: sectionsRow
      sections: sectionRepeater
      x: strip.x + sectionsRow.x
      y: strip.y + sectionsRow.y
    }

    DockRow {
      id: strip
      vertical: window.vertical
      enabled: !window.dock.spaces.reordering
      readonly property real cross: Math.round((window.dockThickness - window.slotSize) / 2)
      x: window.vertical ? cross : window.fitEdge
      y: window.vertical ? window.fitEdge : cross
      spacing: window.fitGap

      AppsButton { id: appsButton; dockWindow: window; visible: window.fit.button }
      Lazy {
        id: pinLoader
        wanted: window.dock.pins.length > 0
        // Also while the last one shrinks away.
        visible: wanted && (window.visiblePins > 0 || !!item && item.naturalLength > 0)
        file: Qt.resolvedUrl("PinnedRow.qml")
        values: ({ dockWindow: window })
      }
      Divider { dockWindow: window; visible: sectionsRow.visible && (appsButton.visible || pinLoader.visible) }

      DockRow {
        id: sectionsRow
        visible: sectionRepeater.count > 0
        vertical: window.vertical
        z: workspaceDrag.source ? 1 : 0
        spacing: window.fit.sectionGap
        Repeater {
          id: sectionRepeater
          model: sectionKeys
          delegate: Section { dockWindow: window }
        }
      }

      // Add room after the last number without refitting the row under
      // the pointer or pushing another icon into overflow.
      Lazy {
        id: plus
        wanted: window.iconDragging && !!window.dragWindows && !!window.screen && !window.overflowing
          && window.fit.width + window.fitGap + window.cellSize <= window.availableLength
        visible: !!item && item.ws > 0
        file: Qt.resolvedUrl("WorkspaceTarget.qml")
        values: ({ dockWindow: window })
      }

      Divider { dockWindow: window; visible: folderLoader.visible && (appsButton.visible || pinLoader.visible || sectionsRow.visible) }
      Lazy {
        id: folderLoader
        wanted: window.dock.config.folders.length > 0 && !!window.dock.files
        visible: window.visibleFolders > 0 && wanted
        file: Qt.resolvedUrl("folders/FolderRow.qml")
        values: ({ dockWindow: window })
      }

      // The tiles and the line before them, which come and go together.
      Lazy {
        id: minimizedLoader
        readonly property string key: "minimized"
        wanted: minimizedKeys.count > 0
        visible: window.fit.rows.minimized.count > 0 && wanted
        file: Qt.resolvedUrl("MinimizedGroup.qml")
        values: ({ dockWindow: window, tiles: minimizedKeys, animateFirst: window.ready && window.shown && window.dock.animates })
        Divider { dockWindow: window; opacity: minimizedLoader.item ? minimizedLoader.item.presence : 0 }
        HoverHandler { id: minimizedHover }
        readonly property bool folded: window.fit.rows.minimized.folded
        Timer {
          running: minimizedHover.hovered && window.canDwell && minimizedLoader.folded && !trayMouse.pressed
          interval: 450
          onTriggered: window.dwell(minimizedLoader)
        }
        MouseArea {
          id: trayMouse
          anchors.fill: parent
          z: 1
          enabled: minimizedLoader.folded && !window.fitFrozen
          Accessible.role: Accessible.Button
          Accessible.name: window.dock.t("minimized.windows")
          Accessible.ignored: !enabled
          Accessible.onPressAction: if (visible && enabled && window.shown && !window.fitFrozen) window.stackExpanded = true
          cursorShape: Qt.PointingHandCursor
          onClicked: window.dwell(minimizedLoader)
        }
      }

      Item {
        id: more
        visible: window.overflowing
        width: window.vertical ? window.slotSize : window.fit.moreWidth
        height: window.vertical ? window.fit.moreWidth : window.slotSize
        Accessible.role: Accessible.Button
        Accessible.name: window.dock.t("overflow.more")
        Accessible.onPressAction: if (visible && enabled && window.shown && !window.fitFrozen) menus.toggleOverflow(more)
        Text {
          anchors.centerIn: parent
          anchors.horizontalCenterOffset: window.iconOffsetX
          anchors.verticalCenterOffset: window.iconOffsetY
          textFormat: Text.PlainText
          text: "»"
          rotation: window.vertical ? 90 : 0
          font.pixelSize: Math.max(1, Math.min(window.fit.moreWidth, Math.round(window.iconSize * 0.9)))
          color: moreMouse.containsMouse || menus.listAnchor === more ? window.dock.ink.accent : window.dock.ink.text
        }
        MouseArea {
          id: moreMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onContainsMouseChanged: if (containsMouse) window.hoverIcon(more, more.Accessible.name); else window.leaveIcon(more)
          onClicked: menus.toggleOverflow(more)
        }
      }
    }
  }

  // A live source repaints if an icon or theme changes. Round outward
  // to multiples of four for quarter scales, including the card edges.
  ShaderEffectSource {
    visible: !!artLayer.target
    sourceItem: visible ? body : null
    hideSource: true
    // A pin or folder can still be lowering as the pointer reaches
    // the row. Include the entire lift, even with dense spacing.
    readonly property int pad: Math.max(2, (shadowLoader.item?.spread ?? 0) + 1,
      Math.round(window.iconSize * 0.18) + window.iconOffset - window.inset - window.gap + 1)
    x: visible ? Math.floor((body.x - pad) / 4) * 4 : 0
    y: visible ? Math.floor((body.y - pad) / 4) * 4 : 0
    width: visible ? Math.ceil((body.x + body.width + pad) / 4) * 4 - x : 0
    height: visible ? Math.ceil((body.y + body.height + pad) / 4) * 4 - y : 0
    sourceRect: visible ? Qt.rect(x - body.x, y - body.y, width, height) : Qt.rect(0, 0, 0, 0)
  }

  Item {
    id: artLayer
    readonly property Item target: window.pulseIcon || window.hoverRow
    TransformWatcher {
      id: artWatch
      a: window.contentItem
      b: artLayer.target
    }
    readonly property point at: {
      // mapToItem alone does not track changes in the parent chain.
      const _ = artWatch.transform
      return target ? target.mapToItem(window.contentItem, 0, 0) : Qt.point(0, 0)
    }
    x: at.x
    y: at.y
    width: window.cellWidth
    height: window.cellHeight
  }

  NameTip {
    id: tip
    dockWindow: window
    readonly property bool dropping: !!files.target || files.adds
    visible: !window.obscured && !!subject && !window.menuOpen && (!window.dragging || window.newWorkspace > 0)
      && !window.previewOpen && !window.folderOpen
    subject: window.newWorkspace ? plus : dropping ? files.target || (folderLoader.visible ? folderLoader : sectionsRow) : files.active ? null : window.hovered
    text: window.newWorkspace ? plus.item.caption : files.target ? window.dock.t("drop.copyInto", files.target.label)
      : files.adds ? window.dock.t("drop.addFolder", files.newFolder.split("/").pop()) : window.hoveredName
  }
}
