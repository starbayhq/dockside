import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../core/Config.js" as Config
import "../core/Workspaces.js" as Workspaces

// A workspace drag stays in the dock window. Translate the real sections
// above their resting places so the row, the grab and the hit targets stay
// still, even as the neighbors make room for a different-sized section.
Item {
  id: drag
  required property var dockWindow
  required property DockRow row
  required property Repeater sections
  readonly property var dock: dockWindow.dock

  property Item source: null
  property int from: -1
  property int to: -1
  property point pressAt
  property point travel
  property real offset: 0
  property bool held: false
  property bool valid: false
  property bool snap: false
  readonly property int duration: dock.duration(180)

  function start(item, at) {
    if (source || dock.spaces.reordering || dockWindow.dragging || item.gone || !dockWindow.canDropOn(item.ws)) return
    dockWindow.dropLeaving(true)
    dockWindow.prepareDrag()
    dockWindow.holdAnchor(row)
    // The panel can expand inward for the lift. Measure travel relative
    // to the anchored row so resizing the surface cannot move the grab.
    pressAt = row.mapFromItem(dockWindow.contentItem, at.x, at.y)
    travel = Qt.point(0, 0)
    from = item.index
    to = from
    offset = 0
    source = item
    held = true
  }

  function move(at) {
    if (!held || !source) return
    var local = row.mapFromItem(dockWindow.contentItem, at.x, at.y)
    travel = Qt.point(local.x - pressAt.x, local.y - pressAt.y)
    var pad = dockWindow.gap
    var inside = local.x >= -pad && local.x <= row.width + pad && local.y >= -pad && local.y <= row.height + pad
    var widths = []
    for (var i = 0; i < sections.count; i++) widths.push(sections.itemAt(i).length)
    var gap = Workspaces.workspaceGap(widths, row.spacing, from, dockWindow.along(travel))
    valid = inside && (gap.to === from || path(gap.to).length > 0)
    to = valid ? gap.to : from
    offset = valid ? gap.offset : 0
  }

  function sectionIds() {
    const keys = sections.model, ids = []
    for (let i = 0; i < keys.count; i++) ids.push(Number(keys.get(i).key))
    return ids
  }

  function path(target) {
    const path = Workspaces.workspacePath(sectionIds(), from, target)
    return path.every(id => dockWindow.canDropOn(id)) ? path : []
  }

  function shift(index) {
    if (!source) return 0
    if (index === from) return held ? dockWindow.along(travel) : offset
    if (index > from && index <= to) return -source.length - row.spacing
    if (index < from && index >= to) return source.length + row.spacing
    return 0
  }

  function release() {
    if (!held) return
    held = false
    if (source && valid && from !== to && dock.spaces.reorder(path(to), dockWindow.screen?.name)) return
    cancel()
  }

  function cancel() {
    held = false
    valid = false
    to = from
    offset = 0
    returnHome.restart()
  }

  Timer { id: returnHome; interval: drag.duration; onTriggered: drag.source = null }

  // Hold each display's rows still until Hyprland reports all the new IDs.
  Connections {
    target: drag.dock.spaces
    function onStarted() {
      for (let i = 0; i < drag.sections.count; i++) {
        const item = drag.sections.itemAt(i)
        item.held = { section: item.section, layout: item.layout }
      }
    }
    function onFinished(path) {
      if (path.length) drag.landed(path)
      else if (drag.source) drag.cancel()
      for (let i = 0; i < drag.sections.count; i++) drag.sections.itemAt(i).held = null
      drag.dockWindow.syncSections()
    }
  }

  // Move the delegates, keeping the numbers in their original slots.
  function landed(path) {
    const keys = sections.model, ids = sectionIds()
    const start = ids.indexOf(path[0]), end = ids.indexOf(path[path.length - 1])
    if (start >= 0 && end >= 0) {
      keys.move(start, end, 1)
      for (let i = Math.min(start, end); i <= Math.max(start, end); i++)
        keys.setProperty(i, "key", String(ids[i]))
    }
    snap = true
    source = null
    row.forceLayout()
    Qt.callLater(function() { drag.snap = false })
  }

  Rectangle {
    property real start: drag.source ? drag.dockWindow.along(drag.source) + drag.offset : 0
    x: drag.dockWindow.vertical ? 0 : start
    y: drag.dockWindow.vertical ? start : 0
    width: drag.source ? drag.source.width : 0
    height: drag.source ? drag.source.height : 0
    radius: Config.innerRadius(drag.dock.radius, drag.dockWindow.gap)
    color: Util.alpha(Commons.Color.accent, 0.08)
    border.color: Util.alpha(Commons.Color.accent, 0.4)
    border.width: Style.normalBorderWidth
    opacity: drag.held && drag.valid ? 1 : 0
    visible: opacity > 0
    Behavior on start {
      enabled: !drag.snap && drag.held
      NumberAnimation { duration: drag.duration; easing.type: Easing.OutCubic }
    }
    Behavior on opacity { NumberAnimation { duration: drag.dock.duration(120) } }
  }
}
