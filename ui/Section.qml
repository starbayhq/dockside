pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import qs.Commons
import "../core/Config.js" as Config
import "../core/Fit.js" as Fit
import "../core/Workspaces.js" as Workspaces

// One workspace: its number, then its apps. One that isn't in front folds into a
// small stack of icons, and opens when the pointer rests on it or it comes to the
// front. A click on the number or the stack goes there, a drag of the number
// moves the whole workspace. Scroll on the number to step through its windows.
Item {
  id: sec

  required property var dockWindow
  required property string key
  required property int index
  readonly property var dock: dockWindow.dock
  readonly property bool vertical: dockWindow.vertical
  readonly property int ws: Number(key)
  // While whole workspaces move, what it showed before: { section, layout }.
  property var held: null
  readonly property var section: held ? held.section : dockWindow.sectionsById[key] || null
  readonly property string layout: held ? held.layout : dock.config.layoutIcons ? dock.spaces.layoutOf(key) : ""
  readonly property var items: section ? section.items : []
  readonly property bool active: !!section && section.active
  onActiveChanged: {
    if (active && dockWindow.previewSection === sec) dockWindow.closePreview()
    // Keep the old row open while the pointer is on the dock and there is room.
    if (!active && section && dockWindow.engaged && !dockWindow.fitFrozen) dockWindow.keepOpen(key)
  }

  // Only a number, when nothing is open on it.
  readonly property bool filled: items.length > 0 || changing
  // Without a dock card, the workspace in front has one of its own.
  readonly property bool standalone: active && filled && dockWindow.bare
  readonly property var ink: standalone ? dock.theme.workspaceInk : dock.ink
  readonly property alias highlight: highlight
  readonly property bool dropTarget: dockWindow.dropSection === sec

  // A fold replaces the fit, but only the two affected rows get new plans.
  readonly property var currentPlan: dockWindow.fit.rows[key]
  readonly property bool gone: !currentPlan
  property var lastPlan: ({ count: 0, label: 0, folded: false })
  readonly property var plan: currentPlan || lastPlan
  onCurrentPlanChanged: if (currentPlan) lastPlan = currentPlan
  // A workspace that is new here grows into the row, and one that is gone shrinks
  // away before the dock lets go of it.
  property bool arrived: !dockWindow.animateSections
  property real presence: arrived && !gone ? 1 : 0
  Behavior on presence {
    enabled: sec.dockWindow.animateSections
    NumberAnimation { duration: sec.dock.duration(180); easing.type: Easing.OutCubic }
  }
  onPresenceChanged: letGo()
  onGoneChanged: letGo()
  // Of several calls Qt keeps one, so that one is about all of them.
  function letGo() { if (gone && presence === 0) Qt.callLater(dockWindow.dropLeaving) }

  readonly property int count: Math.min(plan.count, items.length)
  readonly property bool collapsed: count > 0 && plan.folded
  readonly property string agentState: dock.itemsAgentState(items)
  readonly property bool urgent: dock.config.attention !== "off" && dock.itemsUrgent(items)

  readonly property int pad: dockWindow.fitGap
  readonly property int fullWidth: Fit.rowWidth(dockWindow.metrics, count)
  readonly property int stackWidth: Fit.stackWidth(dockWindow.metrics, count)
  readonly property real rowWidth: changing && row.visible && row.naturalLength > 0 ? row.naturalLength : fullWidth
  // Fit.sectionWidth, with the stationary part outside the animation.
  readonly property real labelWidth: pad + labelBox.length
  readonly property real length: labelWidth + Math.max(pad, content.length)
  // A preview takes its place before the stack has opened.
  readonly property real openLength: labelWidth + Math.max(pad, rowWidth)
  width: vertical ? dockWindow.slotSize : length * presence
  height: vertical ? length * presence : dockWindow.slotSize

  // ---- being dragged, or making room for one that is ----------------------------

  readonly property var sorter: dockWindow.workspaceDrag
  readonly property bool carried: sorter.source === sec
  readonly property bool lifted: carried && sorter.held
  z: carried ? 2 : 0
  property real shift: sorter.shift(index)
  property real lift: lifted ? Math.min(dockWindow.tipRoom,
    Math.max(pad, dockWindow.across(sorter.travel) * dockWindow.inward + dockWindow.slotSize * 0.42)) : 0
  Behavior on shift {
    enabled: !sec.lifted && !sec.sorter.snap
    NumberAnimation { duration: sec.sorter.duration; easing.type: Easing.OutCubic }
  }
  Behavior on lift { NumberAnimation { duration: sec.dock.duration(130); easing.type: Easing.OutCubic } }
  transform: Translate {
    x: sec.vertical ? sec.lift * sec.dockWindow.inward : sec.shift
    y: sec.vertical ? sec.shift : sec.lift * sec.dockWindow.inward
  }
  opacity: (lifted && !sorter.valid ? 0.56 : 1) * presence
  Behavior on opacity { enabled: sec.carried; NumberAnimation { duration: sec.dock.duration(120) } }

  // ---- its icons ------------------------------------------------------------------

  // A switch back to a visited workspace can reuse its delegates and decoded
  // images. Large rows still release theirs once the stack has folded.
  readonly property bool showRow: !collapsed || row.visible || (items.length <= 8 && rowBuilt)
  // Overflow has its own delegates. Build only the part of the row the
  // fit can show. Keep a menu's anchor alive if a resize hides its app.
  readonly property var rowItems: {
    if (!dockWindow.overflowing || count >= items.length) return items
    const fitted = items.slice(0, count)
    const anchor = dockWindow.menus.anchor
    if (anchor?.ws === ws) {
      const index = items.findIndex(item => item.key === anchor.key)
      if (index >= count) fitted.push(items[index])
    }
    return fitted
  }
  readonly property var itemsByKey: {
    var map = new Map()
    if (showRow) rowItems.forEach(function(item, i) { map.set(item.key, { item: item, index: i }) })
    return map
  }

  // An app that opens grows into the row, one that closes shrinks away first:
  // its cell stays (leaving) until then. Not when the row itself is new.
  property bool rowBuilt: false
  function markBuilt() { if (showRow) rowBuilt = true }
  onShowRowChanged: {
    if (showRow) {
      syncKeys()
      Qt.callLater(sec.markBuilt)
    } else {
      keys.clear()
      rowBuilt = false
      leaving = new Set()
    }
  }
  onCollapsedChanged: if (collapsed && leaving.size) syncKeys()
  readonly property bool animateCells: rowBuilt && dockWindow.animateSections && !collapsed
  property var leaving: new Set()
  // How many are growing or shrinking: then the row is followed frame by frame.
  property int growing: 0
  readonly property bool changing: growing > 0

  KeyedModel { id: keys }
  onRowItemsChanged: syncKeys()
  Component.onCompleted: { rowBuilt = showRow; syncKeys(); arrived = true }
  // Disconnecting a display can retire the model's QML context while
  // an update to the fitted prefix is still queued.
  property bool alive: true
  Component.onDestruction: alive = false
  function syncKeys() {
    // On a compressed dock the fold and fitted count can change in
    // either order. Wait for both before building the new prefix.
    if (dockWindow.snapFit) Qt.callLater(sec.applyKeys)
    else applyKeys()
  }
  function applyKeys() {
    if (!alive || !showRow) return
    // A different window of the same app can take focus without any app
    // entering or leaving. No cells need moving or animating in that case.
    if (rowItems.length === keys.count && !leaving.size
        && rowItems.every(function(item, i) { return item.key === keys.get(i).key })) return
    var next = rowItems.map(function(i) { return i.key }), now = next, keep = new Set()
    if (animateCells) {
      var old = []
      for (var i = 0; i < keys.count; i++) old.push(keys.get(i).key)
      next = Workspaces.withLeaving(old, next)
      next.forEach(function(key) { if (now.indexOf(key) < 0) keep.add(key) })
    }
    keys.sync(next)
    if (keep.size || leaving.size) leaving = keep
  }
  // A delegate can outlive its section's QML context. Queue cleanup on
  // the section and handle all cells that finished on the same frame.
  function finishDepartures() {
    if (!alive || !leaving.size) return
    var rest = new Set(leaving)
    for (var i = cells.count - 1; i >= 0; i--) {
      var cell = cells.itemAt(i)
      if (cell && cell.grow === 0 && rest.delete(cell.key)) keys.remove(i)
    }
    if (rest.size !== leaving.size) leaving = rest
  }

  // ---- what lies behind it ----------------------------------------------------------

  Loader {
    anchors.fill: parent
    active: sec.lifted || opacity > 0
    opacity: sec.lifted ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: sec.dock.duration(140) } }
    sourceComponent: Item {
      Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        radius: card.radius
        color: "#26000000"
        transform: Translate { x: -sec.dockWindow.inwardX * sec.pad; y: -sec.dockWindow.inwardY * sec.pad }
      }
      Rectangle {
        id: card
        anchors.fill: parent
        radius: Config.innerRadius(sec.dock.radius, sec.dockWindow.gap)
        color: Look.opaque
        border.color: Util.alpha(sec.dock.ink.accent, 0.7)
        border.width: sec.standalone ? 0 : Style.normalBorderWidth
      }
    }
  }

  Rectangle {
    id: highlight
    anchors.fill: parent
    anchors.margins: sec.dockWindow.bare && sec.pad > 1 ? 1 : 0
    radius: sec.dockWindow.bare && !sec.dock.config.border ? sec.dock.radius
      : Config.innerRadius(sec.dock.radius, sec.dockWindow.gap)
    color: {
      const fill = sec.dock.theme.workspaceFill
      if (sec.standalone) return sec.dropTarget ? Qt.tint(fill, Util.alpha(sec.ink.accent, 0.16)) : fill
      if (sec.dropTarget || sec.active && sec.filled) return sec.dock.theme.currentFill
      // Not "transparent": that is black without alpha, so the fade would flash gray.
      return Util.alpha(sec.dockWindow.bare ? fill : sec.dock.theme.currentFill, 0)
    }
    border.width: sec.dropTarget && !sec.standalone ? 1 : 0
    border.color: sec.ink.accent
    Behavior on color {
      enabled: sec.visible
      ColorAnimation { duration: sec.dock.duration(180) }
    }
  }

  HoverHandler {
    id: hover
    onHoveredChanged: if (sec.dockWindow.previewSection === sec) sec.dockWindow.previewHovered(hovered)
  }
  // A quick sweep across stacks should not request the entire client list
  // for every one. Still prefetch positions well before the 450 ms dwell.
  Timer {
    interval: 120
    running: hover.hovered && !sec.active && sec.dock.config.previews && !sec.dockWindow.dragging
    onTriggered: {
      Hyprland.refreshMonitors()
      if (sec.dockWindow.canPreview) Hyprland.refreshToplevels()
    }
  }
  Timer {
    running: hover.hovered && sec.dockWindow.canDwell && !stackMouse.pressed && !numberMouse.pressed
    interval: 450
    onTriggered: {
      sec.dockWindow.dwell(sec)
      sec.dockWindow.showPreview(sec)
    }
  }

  // ---- its number -------------------------------------------------------------------

  function visit() {
    if (gone || !dockWindow.shown || dockWindow.fitFrozen) return
    dockWindow.goTo(ws)
  }

  Item {
    id: labelBox
    readonly property int length: sec.plan.label || 0
    x: sec.vertical ? 0 : sec.pad
    y: sec.vertical ? sec.pad : 0
    width: sec.vertical ? sec.dockWindow.slotSize : length
    height: sec.vertical ? length : sec.dockWindow.slotSize

    Item {
      id: number
      anchors.fill: parent
      opacity: sec.active || sec.items.length ? 1 : 0.5
      readonly property bool warning: sec.agentState === "waiting" || sec.urgent
      readonly property color color: sec.active ? bold.color : regular.color
      // Move the number and layout mark together during a fold. Keep
      // fractional scales and glyphs that need more room drawn directly.
      layer.enabled: sec.layout !== "" && Number.isInteger(sec.dockWindow.pixelScale)
        && regular.fits && bold.fits
      layer.smooth: true

      // Keep both weights laid out. A switch only changes which one is
      // shown. Each is centered by the outline of its own glyphs.
      component Digit: Text {
        id: label
        textFormat: Text.PlainText
        TextMetrics { id: digit; font: label.font; text: label.text }
        readonly property rect tight: digit.tightBoundingRect
        // Leave a pixel on each side for antialiasing.
        readonly property bool fits: tight.width + 2 * Math.abs(sec.dockWindow.iconOffsetX) + 2 <= number.width
          && tight.height + 2 * Math.abs(sec.dockWindow.iconOffsetY) + 2 <= number.height
        x: parent.width / 2 + sec.dockWindow.iconOffsetX - (tight.x + tight.width / 2)
        y: parent.height / 2 + sec.dockWindow.iconOffsetY - (baselineOffset + tight.y + tight.height / 2)
        text: sec.dockWindow.workspaceLabel(sec.ws)
        font.family: Look.fontFamily
        font.pixelSize: sec.dockWindow.labelSize
        color: number.warning ? sec.ink.warning : font.bold ? sec.ink.accent : sec.ink.text
      }
      Digit { id: regular; visible: !sec.active; font.bold: false }
      Digit { id: bold; visible: sec.active; font.bold: true }
      // Its layout, on the line of the apps' marks.
      Loader {
        active: sec.layout !== ""
        readonly property int side: Math.round(sec.dockWindow.iconSize * 0.16)
        readonly property real inset: Math.max(0, sec.dockWindow.indicatorMargin + (sec.dockWindow.spacing.dot - side) / 2)
        readonly property real cross: sec.dockWindow.leading ? inset : sec.dockWindow.slotSize - side - inset
        x: sec.vertical ? cross : (parent.width - side) / 2
        y: sec.vertical ? (parent.height - side) / 2 : cross
        sourceComponent: Image {
          width: parent.side
          height: width
          source: sec.dock.theme.layoutMark(sec.layout, number, sec.standalone ? sec.ink.surface : sec.dock.theme.backdrop)
          sourceSize: Qt.size(width * 2, height * 2)
          mipmap: true
        }
      }
    }

    MouseArea {
      id: numberMouse
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      Accessible.role: Accessible.PageTab
      Accessible.name: sec.dockWindow.workspaceName(sec.ws)
      Accessible.ignored: sec.gone
      Accessible.selectable: true
      Accessible.selected: sec.active
      Accessible.onPressAction: if (canVisit()) sec.visit()
      Accessible.onScrollUpAction: if (canVisit()) sec.dock.cycleWorkspace(sec.section, -1, false)
      Accessible.onScrollDownAction: if (canVisit()) sec.dock.cycleWorkspace(sec.section, 1, false)
      cursorShape: sec.lifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
      preventStealing: true
      property point pressAt
      property int pressButton: Qt.NoButton
      property bool moved: false
      // Use the same notch size as Omarchy's workspace buttons. Leave
      // unfinished touchpad gestures behind when moving to another number.
      property real wheelRemainder: 0
      hoverEnabled: true
      onExited: wheelRemainder = 0
      function canVisit() {
        return visible && !sec.gone && sec.dockWindow.shown && !sec.dockWindow.fitFrozen
          && !sec.dockWindow.menuOpen && !sec.dockWindow.folderOpen
      }
      onWheel: function(event) {
        if (!event.angleDelta.y || event.buttons || !sec.items.length || !canVisit()) return
        const wheel = Util.wheelSteps(wheelRemainder, event.angleDelta.y)
        wheelRemainder = wheel.remainder
        if (wheel.steps) sec.dock.cycleWorkspace(sec.section, -wheel.steps, true)
      }
      function at(event) { return mapToItem(sec.dockWindow.contentItem, event.x, event.y) }
      onPressed: function(event) {
        // Keep the first grab even before the label has lifted.
        if (pressButton !== Qt.NoButton) return
        if (sec.dockWindow.dragging || sec.dock.spaces.reordering) { event.accepted = false; return }
        pressButton = event.button
        pressAt = at(event)
        moved = false
      }
      onPositionChanged: function(event) {
        if (pressButton !== Qt.LeftButton || !(pressedButtons & Qt.LeftButton)) return
        var p = at(event)
        if (!moved && Math.hypot(p.x - pressAt.x, p.y - pressAt.y) > 6) {
          moved = true
          sec.sorter.start(sec, pressAt)
        }
        if (sec.lifted) sec.sorter.move(p)
      }
      onReleased: function(event) {
        if (event.button !== pressButton) return
        pressButton = Qt.NoButton
        if (sec.lifted) {
          sec.sorter.move(at(event))
          sec.sorter.release()
        } else if (!moved && containsMouse) {
          if (event.button === Qt.RightButton) sec.dockWindow.menus.openSettings(labelBox)
          else sec.visit()
        }
      }
      onCanceled: {
        pressButton = Qt.NoButton
        if (sec.lifted) sec.sorter.cancel()
      }
    }
  }

  // A cell that just finished shrinking stays until finishDepartures.
  function openRow() { return !content.clipped && row.opacity === 1 && !leaving.size ? row : null }
  function iconAt(index) { return cells.itemAt(index)?.art }

  // A neighboring terminal logo can extend into the glow.
  function pulseIcon() {
    if (!openRow()) return null
    let target = null
    for (let i = 0; i < cells.count; ++i) {
      const icon = iconAt(i)
      if (icon?.agent.agent) return null
      if (icon?.lively && icon.urgency === "pulse") target = icon
    }
    return target
  }

  // ---- its apps ---------------------------------------------------------------------

  Item {
    id: content
    x: sec.vertical ? 0 : labelBox.x + labelBox.width
    y: sec.vertical ? labelBox.y + labelBox.height : 0
    width: sec.vertical ? sec.dockWindow.slotSize : length
    height: sec.vertical ? length : sec.dockWindow.slotSize
    // Only the folding animates here. A change in the row is followed frame by
    // frame, or the clip would lag behind the icons it pushes.
    property real progress: sec.collapsed ? 0 : 1
    readonly property real unfold: sec.dockWindow.animateFold ? progress : sec.collapsed ? 0 : 1
    readonly property bool clipped: unfold < 1
    Behavior on progress {
      enabled: sec.visible && sec.dockWindow.animateFold
      NumberAnimation { duration: sec.dock.duration(220); easing.type: Easing.OutCubic }
    }
    readonly property real length: Math.round(sec.stackWidth + (sec.rowWidth - sec.stackWidth) * unfold)

    DockRow {
      id: row
      readonly property bool onTop: sec.dockWindow.hoverRow === row
      // A zoom adds 7.5% on either side. Keep the entire row in
      // paint order when a zoom or a terminal logo can cross a cell.
      readonly property bool separate: {
        if (!onTop || sec.dockWindow.cellSide * 2 < sec.dockWindow.iconSize * 0.075) return false
        for (let i = 0; i < cells.count; ++i) {
          if (sec.iconAt(i)?.agent.agent) return false
        }
        return true
      }
      vertical: sec.vertical
      // Not the stack: it and its badge can hop above the dock.
      anchors.fill: parent
      clip: content.clipped
      // Qt still submits items outside the clip. Keep every cell in the
      // grid, but omit draws beyond the last possible mark, glow or badge.
      // Growing and leaving cells don't have a fixed stride yet.
      // Three 10px bars, the 4px launch dot and three 3px gaps reach
      // at most 22px from center. Allow another quarter cell for artwork.
      readonly property int stride: sec.dockWindow.cellSize
      readonly property real overhang: Math.max(22 - stride / 2, stride / 4)
      // A one- or two-icon row never hides a whole cell behind its stack.
      readonly property bool culling: keys.count > 2 && content.clipped && !sec.changing && !sec.leaving.size
      readonly property int paintCount: culling ? Math.ceil((content.length + overhang) / stride) : keys.count
      // A click while it opens still goes to the stack.
      enabled: !content.clipped
      opacity: sec.collapsed ? 0 : 1
      visible: opacity > 0
      Behavior on opacity {
        enabled: sec.visible && !sec.dockWindow.snapFit
        NumberAnimation { duration: sec.dock.duration(180) }
      }
      Repeater {
        id: cells
        model: sec.showRow ? keys : 0
        delegate: Item {
          id: cell
          readonly property alias art: icon
          required property string key
          required property int index
          readonly property var known: sec.itemsByKey.get(key)
          readonly property bool gone: sec.leaving.has(key)
          visible: gone || (!!known && known.index < sec.count)
          enabled: !gone
          // 0 to 1 as the app comes, back to 0 as it goes.
          property real grow: 1
          readonly property real length: sec.dockWindow.cellSize * grow
          width: sec.vertical ? icon.width : length
          height: sec.vertical ? length : icon.height
          opacity: index < row.paintCount ? grow : 0
          NumberAnimation on grow {
            id: growth
            running: false
            duration: sec.dock.duration(220)
            easing.type: Easing.OutCubic
            onRunningChanged: sec.growing += running ? 1 : -1
            onFinished: if (cell.gone) Qt.callLater(sec.finishDepartures)
          }
          onGoneChanged: { growth.to = gone ? 0 : 1; growth.restart() }
          Component.onCompleted: if (sec.animateCells) { grow = 0; growth.to = 1; growth.restart() }
          Component.onDestruction: if (sec && growth.running) sec.growing--
          // Leave untouched icons in the card. Keep each visited icon
          // above it until the pointer leaves the row, including while
          // the previous zoom or lift is reversing on the render thread.
          Item {
            id: overlay
            property bool visited: false
            readonly property bool tracking: row.onTop && icon.hovered
            onTrackingChanged: if (tracking) visited = true
            readonly property bool above: row.onTop && (!row.separate || visited)
            onAboveChanged: if (!above) visited = false
            parent: above ? sec.dockWindow.artLayer : cell
            visible: above && cell.visible
            x: above ? cell.x + icon.x : 0
            y: above ? cell.y + icon.y : 0
            width: icon.width
            height: icon.height
            z: cell.index
          }
          AppIcon {
            id: icon
            hoverParent: overlay.above ? overlay : null
            anchors.centerIn: parent
            scale: 0.6 + 0.4 * cell.grow
            dockWindow: sec.dockWindow
            ink: sec.ink
            key: cell.key
            item: cell.known ? cell.known.item : null
            ws: sec.ws
          }
        }
      }
    }

    Loader {
      id: stack
      // Keep the small stack when unfolding, too. It holds at most three icons.
      active: sec.count > 0 && (sec.collapsed || content.clipped
        || (sec.dock.config.collapse && (sec.count > 1 || sec.dock.config.collapseSingle)))
      sourceComponent: IconStack {
        dockWindow: sec.dockWindow
        items: sec.items.slice(0, Math.min(sec.count, Fit.STACK_MAX))
        agentState: sec.collapsed ? sec.agentState : ""
        urgent: sec.urgent && sec.dock.config.attention === "bounce"
      }
      // A single fade keeps the two pictures complementary, even when
      // another switch reverses the fold before it finishes.
      opacity: 1 - row.opacity
      visible: opacity > 0
    }
    // Keep a press until release, even if the fan finishes fading
    // before the row finishes opening under the pointer.
    MouseArea {
      id: stackMouse
      anchors.fill: parent
      enabled: sec.count > 0 && !sec.gone && (content.clipped || pressed)
      cursorShape: Qt.PointingHandCursor
      onClicked: sec.visit()
    }
  }
}
