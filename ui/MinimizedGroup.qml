import QtQuick
import Quickshell.Wayland
import qs.Commons
import "../core/Fit.js" as Fit
import "../core/Previews.js" as Previews
import "../core/Windows.js" as Windows

// Minimized windows at the dock's end, as small cards with a still picture of
// each (ui/MinimizedTile.qml). Three or more fold into a stack. The line before
// them comes and goes with the first card, so its room is counted in here.
Item {
  id: tray

  required property var dockWindow
  // { key, leaving } rows. The dock window keeps a leaving one until its card has
  // shrunk away.
  required property var tiles
  // Cards that are there from the start grow into place too, once the dock is up.
  property bool animateFirst: false
  property bool built: false
  Component.onCompleted: Qt.callLater(function() { if (tray) tray.built = true })

  readonly property var dock: dockWindow.dock
  readonly property bool vertical: dockWindow.vertical
  readonly property var plan: dockWindow.fit.rows.minimized
  readonly property bool folded: plan.folded
  // 0 a stack, 1 a row.
  property real progress: folded ? 0 : 1
  Behavior on progress {
    enabled: tray.visible && tray.dockWindow.animateFold
    NumberAnimation { duration: tray.dock.duration(220); easing.type: Easing.OutCubic }
  }
  readonly property real unfold: dockWindow.animateFold ? progress : folded ? 0 : 1

  readonly property int count: Math.min(plan.count, tiles.count)
  readonly property int stacked: Math.min(count, Fit.STACK_MAX)
  readonly property int visibleCount: unfold > 0 ? count : stacked
  readonly property var card: Windows.minimizedCardSize(dockWindow.iconSize)
  readonly property int small: Fit.stackSize(dockWindow.iconSize)
  readonly property int step: Fit.stackStep(small)
  readonly property int rise: Math.max(1, Math.round(small * 0.1))
  readonly property real cardScale: unfold + (1 - unfold) * small / dockWindow.iconSize

  readonly property real rowLength: visibleCount > 0
    ? Fit.stackWidth(dockWindow.metrics, stacked) * (1 - unfold) + Math.max(0, row.naturalLength) * unfold : 0
  // How much of the first card is there: the line and the margins open with it,
  // and at 0 the gap the strip leaves before this group is taken back.
  readonly property real presence: Math.min(1, Math.max(0, rowLength / Math.max(1, dockWindow.cellSize)))
  readonly property real margin: dockWindow.fit.cardPad * presence
  readonly property real leadSpace: margin + (1 + dockWindow.fitGap * 2) * presence - dockWindow.fitGap
  readonly property real length: visibleCount > 0 ? Math.round(leadSpace + rowLength + margin) : 0
  visible: visibleCount > 0
  implicitWidth: vertical ? dockWindow.slotSize : length
  implicitHeight: vertical ? length : dockWindow.slotSize

  // ---- pictures -------------------------------------------------------------------

  // Taken one at a time and kept as a small picture, since some compositors hand
  // out full-size buffers whatever is asked for. Displays are asked about only
  // while a card waits for its picture.
  property Item subject: null
  readonly property bool waiting: dockWindow.shown && dock.displayAwake && !dock.sessionLocked && wanted > 0 && !tired.expired
  // Cards count themselves in and out.
  property int wanted: 0
  property bool counted: false
  function countIn() {
    if (counted === waiting) return
    counted = waiting
    dock.outputs.viewers += counted ? 1 : -1
  }
  onWaitingChanged: { countIn(); next() }
  Component.onDestruction: if (counted) dock.outputs.viewers--
  // A window whose display stays off must not keep it asking. Only the time that
  // the dock is out counts, and it starts again every time it comes out.
  Timer {
    id: tired
    property bool expired: false
    interval: 10000
    running: tray.waiting
    onTriggered: expired = true
  }
  readonly property bool out: dockWindow.shown
  onOutChanged: tired.expired = false
  onWantedChanged: { tired.expired = false; if (tired.running) tired.restart(); Qt.callLater(tray.next) }

  readonly property var awake: dock.outputs.awake
  onAwakeChanged: Qt.callLater(tray.next)
  function mayTake(tile) {
    return tile && tile.wantsPicture && dock.outputs.mayCapture(dockWindow.monitor) && dock.outputs.mayCapture(tile.win.monitor)
  }
  function next() {
    if (!waiting || (subject && !mayTake(subject))) subject = null
    if (!waiting || subject) return
    var best = null
    for (var i = 0; i < repeater.count; i++) {
      var tile = repeater.itemAt(i)
      // Each gets a first try before any gets a second.
      if (mayTake(tile) && (!best || tile.tries < best.tries)) best = tile
    }
    subject = best
  }
  // A lock or a display that goes off in between doesn't count as a try.
  function taken(tile, picture) {
    if (subject !== tile) return
    if (mayTake(tile)) {
      if (picture && picture.url) tile.picture = picture
      else tile.tries++
    }
    subject = null
    Qt.callLater(tray.next)
  }

  // On startup the bar and the dock still take their edges, and Hyprland resizes
  // the parked windows with every step.
  Loader {
    id: capture
    active: !!tray.subject && settled.done
    opacity: 0
    sourceComponent: ScreencopyView {
      id: view
      readonly property Item tile: tray.subject
      live: false
      captureSource: tile ? tile.win.toplevel : null
      constraintSize: Qt.size(Windows.MINIMIZED_THUMB_SIZE, Windows.MINIMIZED_THUMB_SIZE)
      // grabToImage counts in device pixels.
      readonly property int side: Math.max(1, Math.floor(Windows.MINIMIZED_THUMB_SIZE / Math.max(1, tray.dockWindow.pixelScale)))
      readonly property var frame: Previews.fitSize(sourceSize.width, sourceSize.height, side, side)
      width: Math.max(1, Math.round(frame.width))
      height: Math.max(1, Math.round(frame.height))
      property bool copying: false
      function copy() {
        // The card can be restored or previews switched off between
        // hasContentChanged and this call. A detached view can still
        // exist for a turn, but has already lost its QML context.
        if (!view || capture.item !== view || !hasContent || copying || !tray.waiting || !tray.mayTake(tile)) return
        copying = true
        var of = tile
        if (!grabToImage(function(result) {
          if (tray && view && capture.item === view) tray.taken(of, result)
        }, Qt.size(width, height))) tray.taken(of, null)
      }
      onHasContentChanged: Qt.callLater(view.copy)
      Component.onCompleted: Qt.callLater(view.copy)
      Timer { interval: 750; running: true; onTriggered: tray.taken(view.tile, null) }
    }
  }
  Timer { id: settled; property bool done: false; interval: 250; running: true; onTriggered: done = true }

  // ---- cards ----------------------------------------------------------------------

  // Every card has the same outline, including while the stack unfolds.
  // Share one texture for the mask. Each tile still owns its picture.
  readonly property alias corners: corners
  Rectangle {
    id: corners
    width: tray.card.width
    height: tray.card.height
    radius: GraphicsInfo.api === GraphicsInfo.Software ? 0 : Math.min(Style.cornerRadius, 2)
    visible: false
    layer.enabled: radius > 0 && tray.visible
  }

  DockRow {
    id: row
    vertical: tray.vertical
    x: tray.vertical ? 0 : Math.max(0, Math.round(tray.leadSpace))
    y: tray.vertical ? Math.max(0, Math.round(tray.leadSpace)) : 0
    Repeater {
      id: repeater
      model: tray.tiles
      delegate: MinimizedTile { group: tray }
    }
  }
}
