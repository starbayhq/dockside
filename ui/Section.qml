import QtQuick
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import "../core/Config.js" as Config
import "../core/Fit.js" as Fit
import "../core/Workspaces.js" as Workspaces

// One workspace: its number, then its apps. One that isn't in front folds into a
// small stack of icons, and opens when the pointer rests on it or it comes to the
// front. A click on the number or the stack goes there, a drag of the number
// moves the whole workspace.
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
  // The one before stays open while the pointer is on the dock and there is room.
  onActiveChanged: if (!active && section && dockWindow.engaged && !dockWindow.fitFrozen) dockWindow.keepOpen(key)

  // Only a number, when nothing is open on it.
  readonly property bool filled: items.length > 0 || changing
  // Without a dock card, the workspace in front has one of its own.
  readonly property bool standalone: active && filled && dockWindow.bare
  readonly property var ink: standalone ? dock.theme.workspaceInk : dock.ink
  readonly property alias highlight: highlight
  readonly property bool dropTarget: dockWindow.dropSection === sec

  readonly property bool gone: !dockWindow.fit.rows[key]
  property var lastPlan: ({ count: 0, label: 0, folded: false })
  readonly property var plan: dockWindow.fit.rows[key] || lastPlan
  onPlanChanged: lastPlan = plan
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

  readonly property int pad: dockWindow.fit.gap
  readonly property int fullWidth: Fit.rowWidth(dockWindow.fit, count)
  readonly property int stackWidth: Fit.stackWidth(dockWindow.fit, count)
  readonly property real rowWidth: changing && row.visible && row.naturalLength > 0 ? row.naturalLength : fullWidth
  readonly property real length: Fit.sectionWidth(dockWindow.fit, labelBox.length, content.length)
  // A preview takes its place before the stack has opened.
  readonly property real openLength: Fit.sectionWidth(dockWindow.fit, labelBox.length, rowWidth)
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

  readonly property bool showRow: !collapsed || row.visible
  readonly property var itemsByKey: {
    var map = {}
    if (showRow) items.forEach(function(item, i) { map[item.key] = { item: item, index: i } })
    return map
  }

  // An app that opens grows into the row, one that closes shrinks away first:
  // its cell stays (leaving) until then. Not when the row itself is new.
  property bool rowBuilt: false
  onShowRowChanged: {
    if (showRow) {
      syncKeys()
      Qt.callLater(function() { if (sec && sec.showRow) sec.rowBuilt = true })
    } else {
      rowBuilt = false
      leaving = ({})
    }
  }
  onCollapsedChanged: if (collapsed && Object.keys(leaving).length) syncKeys()
  readonly property bool animateCells: rowBuilt && dockWindow.animateFold && !collapsed && dock.animates
  property var leaving: ({})
  // How many are growing or shrinking: then the row is followed frame by frame.
  property int growing: 0
  readonly property bool changing: growing > 0

  KeyedModel { id: keys }
  onItemsChanged: syncKeys()
  Component.onCompleted: { rowBuilt = showRow; syncKeys(); arrived = true }
  function syncKeys() {
    if (!showRow) return
    var next = items.map(function(i) { return i.key }), now = next, keep = {}
    if (animateCells) {
      var old = []
      for (var i = 0; i < keys.count; i++) old.push(keys.get(i).key)
      next = Workspaces.withLeaving(old, next)
      next.forEach(function(key) { if (now.indexOf(key) < 0) keep[key] = true })
    }
    keys.sync(next)
    if (Object.keys(keep).length || Object.keys(leaving).length) leaving = keep
  }
  function depart(key) {
    if (!leaving[key]) return
    for (var i = 0; i < keys.count; i++) if (keys.get(i).key === key) { keys.remove(i); break }
    var rest = Object.assign({}, leaving)
    delete rest[key]
    leaving = rest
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
    Behavior on color { ColorAnimation { duration: sec.dock.duration(180) } }
  }

  HoverHandler {
    id: hover
    onHoveredChanged: {
      if (!hovered) { if (sec.dockWindow.previewSection === sec) sec.dockWindow.previewHovered(false) }
      else if (sec.dock.config.previews && !sec.active && !sec.dockWindow.dragging) {
        // Know where the windows are by the time the preview opens, and whether
        // its display is on.
        Hyprland.refreshMonitors()
        if (sec.dockWindow.canPreview) Hyprland.refreshToplevels()
      }
    }
  }
  Timer {
    running: hover.hovered && sec.dockWindow.canDwell
    interval: 450
    onTriggered: {
      sec.dockWindow.dwell(sec)
      sec.dockWindow.showPreview(sec)
    }
  }

  // ---- its number -------------------------------------------------------------------

  Item {
    id: labelBox
    readonly property int length: sec.plan.label || 0
    x: sec.vertical ? 0 : sec.pad
    y: sec.vertical ? sec.pad : 0
    width: sec.vertical ? sec.dockWindow.slotSize : length
    height: sec.vertical ? length : sec.dockWindow.slotSize

    Item {
      anchors.fill: parent
      opacity: sec.active || sec.items.length ? 1 : 0.5

      // Centered by the digits' own outline, not by their text box.
      TextMetrics { id: digit; font: label.font; text: label.text }
      Text {
        id: label
        readonly property rect tight: digit.tightBoundingRect
        x: parent.width / 2 + sec.dockWindow.iconOffsetX - (tight.x + tight.width / 2)
        y: parent.height / 2 + sec.dockWindow.iconOffsetY - (baselineOffset + tight.y + tight.height / 2)
        textFormat: Text.PlainText
        text: Workspaces.spaceSlot(sec.ws)
        font.family: Look.fontFamily
        font.pixelSize: sec.dockWindow.fit.font
        font.bold: sec.active
        color: sec.agentState === "waiting" || sec.urgent ? sec.ink.warning : sec.active ? sec.ink.accent : sec.ink.text
      }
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
          source: sec.dock.theme.layoutMark(sec.layout, label.color, sec.standalone ? sec.ink.surface : sec.dock.theme.backdrop)
          sourceSize: Qt.size(width * 2, height * 2)
          mipmap: true
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: sec.lifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
      preventStealing: true
      property point pressAt
      property bool moved: false
      function at(event) { return mapToItem(sec.dockWindow.contentItem, event.x, event.y) }
      onPressed: function(event) {
        if (sec.dockWindow.dragging || sec.dock.spaces.reordering) { event.accepted = false; return }
        pressAt = at(event)
        moved = false
      }
      onPositionChanged: function(event) {
        if (!(pressedButtons & Qt.LeftButton)) return
        var p = at(event)
        if (!moved && Math.hypot(p.x - pressAt.x, p.y - pressAt.y) > 6) {
          moved = true
          sec.sorter.start(sec, pressAt)
        }
        if (sec.lifted) sec.sorter.move(p)
      }
      onReleased: function(event) {
        if (!sec.lifted) return
        sec.sorter.move(at(event))
        sec.sorter.release()
      }
      onClicked: function(event) {
        if (moved) return
        if (event.button === Qt.RightButton) sec.dockWindow.menus.openSettings(labelBox)
        else sec.dock.goTo(sec.ws)
      }
      onCanceled: if (sec.lifted) sec.sorter.cancel()
    }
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
    Behavior on progress {
      enabled: sec.dockWindow.animateFold
      NumberAnimation { duration: sec.dock.duration(220); easing.type: Easing.OutCubic }
    }
    readonly property real length: Math.round(sec.stackWidth + (sec.rowWidth - sec.stackWidth) * unfold)

    DockRow {
      id: row
      vertical: sec.vertical
      // Not the stack: it and its badge can hop above the dock.
      anchors.fill: parent
      clip: content.unfold < 1
      // A click while it opens still goes to the stack.
      enabled: content.unfold === 1
      opacity: sec.collapsed ? 0 : 1
      visible: opacity > 0
      Behavior on opacity { enabled: !sec.dockWindow.snapFit; NumberAnimation { duration: sec.dock.duration(180) } }
      Repeater {
        model: sec.showRow ? keys : 0
        delegate: Item {
          id: cell
          required property string key
          readonly property var known: sec.itemsByKey[key]
          readonly property bool gone: !!sec.leaving[key]
          visible: gone || (!!known && known.index < sec.count)
          enabled: !gone
          // 0 to 1 as the app comes, back to 0 as it goes.
          property real grow: 1
          readonly property real length: sec.dockWindow.cellSize * grow
          width: sec.vertical ? icon.width : length
          height: sec.vertical ? length : icon.height
          opacity: grow
          NumberAnimation on grow {
            id: growth
            running: false
            duration: sec.dock.duration(220)
            easing.type: Easing.OutCubic
            onRunningChanged: sec.growing += running ? 1 : -1
            onFinished: if (cell.gone) {
              var key = cell.key
              Qt.callLater(function() { if (sec) sec.depart(key) })
            }
          }
          onGoneChanged: { growth.to = gone ? 0 : 1; growth.restart() }
          Component.onCompleted: if (sec.animateCells) { grow = 0; growth.to = 1; growth.restart() }
          Component.onDestruction: if (sec && growth.running) sec.growing--
          AppIcon {
            id: icon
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

    Lazy {
      id: stack
      wanted: sec.count > 0 && (sec.collapsed || content.unfold < 1)
      file: Qt.resolvedUrl("IconStack.qml")
      values: ({
        dockWindow: sec.dockWindow,
        items: Qt.binding(function() { return sec.items.slice(0, Math.min(sec.count, Fit.STACK_MAX)) }),
        agentState: Qt.binding(function() { return sec.collapsed ? sec.agentState : "" }),
        urgent: Qt.binding(function() { return sec.urgent && sec.dock.config.attention === "bounce" }),
        enabled: Qt.binding(function() { return sec.collapsed || content.unfold < 1 })
      })
      opacity: sec.collapsed ? 1 : 0
      visible: opacity > 0
      Behavior on opacity { enabled: !sec.dockWindow.snapFit; NumberAnimation { duration: sec.dock.duration(180) } }
      Connections {
        target: stack.item
        function onClicked() { sec.dock.goTo(sec.ws) }
      }
    }
  }
}
