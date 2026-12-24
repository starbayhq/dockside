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
  onVerticalChanged: if (ready) panelLength = lengthOf(window)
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

  readonly property string barEdge: dock.barEdge
  onBarEdgeChanged: if (ready && menuOpen) menus.close()
  readonly property int barSize: dock.bar && screen ? (dock.bar.barSizes?.[screen.name] || dock.bar.barSize || 0) : 0
  // Hyprland may shorten this window at the bar, while the overlay spans the
  // whole display.
  readonly property int startInset: {
    if (!screen || barEdge === (vertical ? "bottom" : "right")) return 0
    const barFirst = barEdge === (vertical ? "top" : "left")
    const inset = barFirst && barSize ? barSize : report?.reserved?.[vertical ? 1 : 0] || 0
    return Math.max(0, Math.min(lengthOf(screen) - panelLength, inset))
  }
  readonly property int screenX: vertical ? (leading ? 0 : screenDepth - width) : startInset
  readonly property int screenY: vertical ? startInset : (leading ? 0 : screenDepth - height)

  // Its report is often incomplete at startup, so only an explicit "off" counts.
  readonly property bool outputOff: report?.dpmsStatus === false || report?.disabled === true
  readonly property bool fullscreen: dock.places.some(function(p) { return p.fullscreen && p.ws === window.monitorWs })
  // Nothing of the dock may show or take the pointer.
  readonly property bool obscured: outputOff || fullscreen || Windows.scratchpadOpen(monitor)
  onObscuredChanged: if (obscured) resetInteraction()
  function resetInteraction() {
    closePreview()
    revealTimer.stop()
    hovered = null
    revealed = false
    files.clear()
    draggingOut = false
    menus.close()
    closeFolder()
    cancelDrag()
    if (workspaceDrag.held) workspaceDrag.cancel()
  }

  // ---- sizes ----------------------------------------------------------------------

  readonly property var spacing: Fit.spacing(dock.config.density, Style.spacing.sm, Style.spacing.md)
  readonly property bool bare: !Config.hasBackground(dock.config)
  readonly property int gap: spacing.gap
  readonly property int requestedSize: Math.round(dock.config.iconSize * Style.fontScale)
  readonly property int iconSize: fit.size
  readonly property int indicatorMargin: Math.max(1, Math.round(fit.inset / 3))
  // The marks need 2px of clearance. Icons fill at most 90% of their box, so
  // their own margin counts, and they rise only when that is not enough.
  readonly property int iconOffset: Math.max(0, indicatorMargin + spacing.dot + 2 - fit.inset - Math.round(iconSize * 0.05))
  readonly property int iconOffsetX: iconOffset * inwardX
  readonly property int iconOffsetY: iconOffset * inwardY
  // An icon's room across the dock and along it.
  readonly property int slotSize: fit.slot
  readonly property int cellSize: fit.cell
  readonly property int cellWidth: vertical ? slotSize : cellSize
  readonly property int cellHeight: vertical ? cellSize : slotSize
  readonly property int dockThickness: Math.max(slotSize, heldSlotSize) + gap * 2
  readonly property int edgeGap: Math.max(4, Style.spacing.md - 1)
  readonly property int dockExtent: dockThickness + edgeGap
  readonly property int previewHeight: Math.round(200 * Style.fontScale)
  // Names beside a vertical dock need room for a line of text. Both stay within
  // a display smaller than that.
  readonly property int tipRoom: Math.max(0, Math.min(screenDepth - dockExtent, vertical
    ? Math.round(320 * Style.fontScale) : Math.max(48, Math.round(requestedSize * 1.6))))
  readonly property int popupRoom: Math.max(0, Math.min(screenDepth - dockExtent, vertical
    ? Math.max(Math.round(720 * Style.fontScale), Math.round(screenDepth * 0.72))
    : Math.max(Style.spacing.popupRowHeight * 20, previewHeight + Style.spacing.md * 2 + gap,
               Math.round(screenDepth * 0.62))))

  readonly property alias pixels: pixels
  Pixels {
    id: pixels
    // One dock reads the wallpaper for all of them.
    wallpaper: window.dock.dockWindows[0] === window && window.screen
      ? { url: window.dock.theme.wallpaper, width: window.screen.width, height: window.screen.height, edge: window.position } : null
    onSampled: function(url, tone) { window.dock.theme.sampled(url, tone) }
  }

  // ---- the window -------------------------------------------------------------------

  color: "transparent"
  WlrLayershell.namespace: "dockside"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }
  implicitWidth: vertical ? dockExtent + tipRoom : 0
  implicitHeight: vertical ? 0 : dockExtent + tipRoom
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: obscured || autohide !== "off" ? 0 : dockExtent

  mask: Region {
    item: window.obscured ? null : window.shown ? body : revealStrip
    Region { item: !window.obscured && window.dragging ? window.contentItem : null }
    // A dock that hides keeps its edge while out, or a pointer sliding along the
    // screen's edge would drop it and call it straight back.
    Region { item: !window.obscured && window.shown && window.covered ? revealStrip : null }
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
  readonly property bool covered: {
    if (autohide !== "smart") return autohide === "always"
    if (!area || monitorWs < 1) return false
    return Windows.coversEdge(dock.places.filter(function(p) {
      return p.ws === window.monitorWs && (!p.monitor || p.monitor === window.monitor)
    }), area, position, dockExtent + gap)
  }
  property bool revealed: false
  readonly property bool busy: files.active || menuOpen || previewOpen || folderOpen || dragging || bodyHover.hovered || welcomeOpen
  readonly property bool shown: !obscured && (!covered || revealed || busy)
  function updateHide() {
    if (revealed && !busy && !edgeHover.hovered) hideTimer.restart()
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
    // Files dragged to the edge bring it up too.
    DropArea { anchors.fill: parent; onEntered: window.revealed = true }
  }

  // ---- what it shows ------------------------------------------------------------------

  // Each display has its own ten of Omarchy's workspaces.
  readonly property int block: Workspaces.monitorBlock(dock.spaces.blocks, screen ? screen.name : "", monitorWs)
  // The last result, so that what stayed the same keeps its objects.
  readonly property var last: ({ sections: [] })
  readonly property var sections: last.sections = dock.sectionsFor(block, screen ? screen.name : "", monitorWs, last.sections)
  readonly property var sectionsById: {
    var map = {}
    sections.forEach(function(s) { map[s.id] = s })
    return map
  }
  function sectionIds() { return sections.map(function(s) { return s.id }).join() }
  onSectionsChanged: if (workspaceDrag.held && sectionIds() !== dragIds) workspaceDrag.cancel()

  KeyedModel { id: sectionKeys }
  // One that opens or closes grows and shrinks (ui/Section.qml), and stays in the
  // row until it has gone.
  readonly property bool animateSections: ready && shown && animateFold && dock.animates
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

  // The kept apps at the front. The plan counts them itself, as this property can
  // still be about the windows before a change.
  function atFront() { return Workspaces.atFront(dock.pins, sections, minimized) }
  readonly property var pins: atFront()

  Component.onCompleted: {
    syncMinimized()
    panelLength = lengthOf(window)
    ready = true
    updateFit()
  }
  property bool ready: false

  // ---- fitting it in ------------------------------------------------------------------

  // The widest a number can be, in bold, measured apart from the size being
  // solved for: focusing a workspace must not cost its neighbors a pixel.
  FontMetrics { id: digits; font.family: Look.fontFamily; font.pixelSize: 100; font.bold: true }
  readonly property var digitWidths: new Map()
  function digitWidth(number) {
    var key = digits.font.family + " " + number
    if (!digitWidths.has(key)) digitWidths.set(key, digits.advanceWidth(String(number)) / 100)
    return digitWidths.get(key)
  }
  readonly property var fitInput: {
    var c = dock.config, opened = openItems
    return {
      available: panelLength || (screen ? lengthOf(screen) : 0),
      vertical: vertical,
      size: requestedSize, scale: Style.fontScale, md: spacing.inset, side: spacing.side, sm: gap, xs: Style.spacing.xs,
      hot: opened.includes(hotKey) ? hotKey : "",
      sections: sections.map(function(s) {
        var key = String(s.id), count = s.items.length, visit = opened.indexOf(key)
        return { key: key, count: count, visit: visit, active: s.active, digits: digitWidth(Workspaces.spaceSlot(s.id)),
          folded: c.collapse && !s.active && (count > 1 || c.collapseSingle) && visit < 0 }
      }),
      button: c.menuButton !== "hidden", pins: atFront().length, folders: c.folders.length,
      minimized: Windows.minimizedGroup(minimizedKeys.count, opened.indexOf("minimized"), minimized.length)
    }
  }
  // Most updates change nothing here, and then nothing is laid out again.
  readonly property string fitSignature: JSON.stringify(fitInput)
  property var fit: Fit.plan(fitInput)
  property bool plannedVertical: false
  property int heldSlotSize: 0
  property string dragIds: ""
  readonly property bool fitFrozen: dragging || dock.spaces.reordering || files.active || draggingOut
  // A Behavior that is turned off still finishes the animation it is in, so take
  // the final width at once where there is no room to spare.
  property bool snapFit: false
  readonly property bool animateFold: !snapFit && !fitFrozen
  function updateFit() {
    if (!ready || fitFrozen) return
    plannedVertical = vertical
    var next = Fit.plan(fitInput, fit)
    snapFit = fit.level > 0 || !Fit.animationFits(fitInput, next)
    fit = next
    syncSections()
    if (!next.overflow && (menus.overflowOpen || menus.anchor === more)) menus.close()
  }
  onFitSignatureChanged: {
    // Let both dimensions settle when the dock turns, or fitting to the old
    // thickness would feed a resize back into this.
    if (plannedVertical !== vertical) Qt.callLater(window.updateFit)
    else updateFit()
  }
  onFitFrozenChanged: if (fitFrozen) dragIds = sectionIds(); else updateFit()

  // ---- folding, and staying put under the pointer ---------------------------------------

  // What the pointer opened, the last one last. The one before stays open while
  // there is room.
  property var openItems: []
  property string hotKey: ""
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
  function stripStart(item) { return along(strip) + along(item) + (!item.parent || item.parent === strip ? 0 : along(item.parent)) }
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
    if (!engaged) { lastDwell = -100; settle.restart(); return }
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
      toCenter.restart()
    }
  }

  // ---- what it opens ----------------------------------------------------------------------

  readonly property alias menus: menus
  readonly property bool menuOpen: menus.open
  Menus { id: menus; dockWindow: window; overflowButton: more }

  property Item hovered: null
  property string hoveredName: ""
  function hoverIcon(item, name) {
    if (item) { hovered = item; hoveredName = name }
    else hovered = null
  }

  // A workspace's picture: it comes up once the pointer has rested on a section
  // that isn't in front, and stays while the pointer is on either of them.
  property Item previewSection: null
  readonly property bool previewOpen: !!previewSection
  readonly property bool canPreview: dock.config.previews && !dock.sessionLocked && !obscured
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
  onOpenFolderItemChanged: draggingOut = false
  // A file is on its way out of the open folder.
  property bool draggingOut: false
  function folderIcon(index) { return folderLoader.item ? folderLoader.item.itemAt(index) : null }
  function toggleFolder(icon) {
    var opening = openFolderItem !== icon
    menus.close()
    closePreview()
    hovered = null
    if (opening) icon.openNow()
    openFolderItem = opening ? icon : null
  }
  function closeFolder() { openFolderItem = null }

  readonly property bool welcomeOpen: !!dock.omarchy && dock.omarchy.welcome && !!screen && dock.omarchy.screen === screen.name
    && !obscured && !dock.sessionLocked && !dock.settingsOpen && !menuOpen && !folderOpen && !previewOpen && !iconDragging && !files.active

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

  // An app goes to another workspace with its windows, a kept app to another
  // place in its row, and that or a folder off the dock.
  property bool iconDragging: false
  readonly property bool dragging: iconDragging || !!workspaceDrag.source
  property point dragAt
  property string dragKey: ""
  property int dragWs: 0
  property int dragFolder: -1
  property bool dragsPin: false
  readonly property int dragPin: dragsPin ? pins.indexOf(dragKey) : -1
  // The section to drop the app on.
  readonly property Item dropSection: {
    if (!iconDragging || dragFolder >= 0 || dragsPin) return null
    for (var i = 0; i < sectionRepeater.count; i++) {
      var section = sectionRepeater.itemAt(i)
      if (section && section.ws !== dragWs && inside(section, dragAt)) return section
    }
    return null
  }
  // Let go now and it leaves the dock.
  readonly property bool dropsOff: iconDragging && (dragFolder >= 0 || dragsPin)
    && (across(dragAt) - across(body)) * inward > slotSize + (leading ? dockThickness : 0)

  function startDrag(at, key, ws, folder) {
    menus.close()
    closeFolder()
    closePreview()
    hovered = null
    dragKey = key
    dragWs = ws
    dragFolder = folder
    dragAt = at
    dragsPin = ws < 0 && folder < 0
    iconDragging = true
  }
  function endDrag(at) {
    if (!iconDragging) return
    dragAt = at
    var section = sectionsById[dragWs], target = dropSection, off = dropsOff, folder = dragFolder, key = dragKey
    var pin = dragPin, place = pin >= 0 && pinLoader.item ? pinLoader.item.to : -1
    var item = section && target ? section.items.find(function(i) { return i.key === key }) : null
    cancelDrag()
    if (item) dock.moveWindows(item.windows, target.ws)
    else if (off && folder >= 0) dock.editFolder(folder, null)
    else if (off && pin >= 0) dock.togglePin(key)
    else if (place >= 0 && place !== pin) dock.movePin(key, pins[place])
  }
  function cancelDrag() {
    iconDragging = false
    dragKey = ""
    dragFolder = -1
    dragsPin = false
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

  readonly property alias bodyItem: body
  readonly property real bodyStart: body.start
  readonly property alias appsButton: appsButton
  readonly property alias overflowButton: more
  readonly property alias workspaceDrag: workspaceDrag
  readonly property alias fileDrop: files
  readonly property real visibleExtent: body.edgeOffset + dockThickness

  Loader {
    anchors.fill: body
    active: body.visible && window.dock.config.shadow && body.color.a > 0
    sourceComponent: Shadow { dockWindow: window; card: body }
  }

  Rectangle {
    id: body
    readonly property real length: window.lengthOf(strip) + window.fit.edge * 2
    readonly property bool returning: toCenter.running && !!window.anchorItem
    readonly property real centered: (window.panelLength - (returning ? window.fit.width : length)) / 2
    readonly property real anchored: returning ? window.anchorSnap
      : window.anchorItem && window.anchorItem.parent && window.anchorItem.visible
      ? window.anchorAt - window.stripStart(window.anchorItem)
      : window.centering < 1 ? window.anchorSnap : centered
    readonly property real start: Math.max(0, Math.min(window.panelLength - length,
      Math.round(anchored + (centered - anchored) * window.centering)))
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
    opacity: window.obscured ? 0 : 1
    // There can be nothing at all to show.
    visible: !window.obscured && (window.shown || window.visibleExtent > 0) && length > window.fit.edge * 2

    HoverHandler {
      id: bodyHover
      onPointChanged: if (hovered) window.pickAnchor(point.position)
    }
    // A right click between the icons gets the settings, also without the apps
    // button.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.RightButton
      onClicked: function(event) {
        spot.x = event.x
        spot.y = event.y
        menus.openSettings(spot)
      }
      Item { id: spot; width: 1; height: 1 }
    }
    FileDrop { id: files; anchors.fill: parent; dockWindow: window }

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
      x: window.vertical ? cross : window.fit.edge
      y: window.vertical ? window.fit.edge : cross
      spacing: window.fit.gap

      AppsButton { id: appsButton; dockWindow: window; visible: window.fit.button }
      Lazy {
        id: pinLoader
        wanted: window.dock.pins.length > 0
        // Also while the last one shrinks away.
        visible: wanted && (window.fit.pins > 0 || !!item && item.naturalLength > 0)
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

      Divider { dockWindow: window; visible: folderLoader.visible && (appsButton.visible || pinLoader.visible || sectionsRow.visible) }
      Lazy {
        id: folderLoader
        wanted: window.dock.config.folders.length > 0 && !!window.dock.files
        visible: window.fit.folders > 0 && wanted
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
          running: minimizedHover.hovered && window.canDwell && minimizedLoader.folded
          interval: 450
          onTriggered: window.dwell(minimizedLoader)
        }
        MouseArea {
          anchors.fill: parent
          z: 1
          enabled: minimizedLoader.folded && !window.fitFrozen
          cursorShape: Qt.PointingHandCursor
          onClicked: window.dwell(minimizedLoader)
        }
      }

      Item {
        id: more
        visible: window.fit.overflow
        width: window.vertical ? window.slotSize : window.fit.moreWidth
        height: window.vertical ? window.fit.moreWidth : window.slotSize
        Accessible.role: Accessible.Button
        Accessible.name: window.dock.t("overflow.more")
        Accessible.onPressAction: menus.toggleOverflow()
        Text {
          anchors.centerIn: parent
          anchors.horizontalCenterOffset: window.iconOffsetX
          anchors.verticalCenterOffset: window.iconOffsetY
          textFormat: Text.PlainText
          text: "»"
          rotation: window.vertical ? 90 : 0
          font.pixelSize: Math.max(1, Math.min(window.fit.moreWidth, Math.round(window.iconSize * 0.9)))
          color: moreMouse.containsMouse || menus.overflowOpen ? window.dock.ink.accent : window.dock.ink.text
        }
        MouseArea {
          id: moreMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onContainsMouseChanged: window.hoverIcon(containsMouse ? more : null, more.Accessible.name)
          onClicked: menus.toggleOverflow()
        }
      }
    }
  }

  NameTip {
    dockWindow: window
    readonly property bool dropping: !!files.target || files.adds
    visible: !window.obscured && !!subject && !window.menuOpen && !window.dragging && !window.previewOpen && !window.folderOpen
    subject: dropping ? files.target || (folderLoader.visible ? folderLoader : sectionsRow) : files.active ? null : window.hovered
    text: files.target ? window.dock.t("drop.copyInto", files.target.folder.name)
      : files.adds ? window.dock.t("drop.addFolder", files.newFolder.split("/").pop()) : window.hoveredName
  }
}
