import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import "../core/Windows.js" as Windows

// A minimized window's card: a still picture of it with its app's icon in the
// corner, or just the icon. A click brings the window back.
Item {
  id: tile

  required property var group
  required property string key
  required property bool leaving
  required property int index
  readonly property var dockWindow: group.dockWindow
  readonly property var dock: group.dock
  readonly property bool vertical: group.vertical
  readonly property var win: dockWindow.minimizedByKey[key] || null
  readonly property string app: win && win.key ? win.key : ""
  readonly property string tooltip: win ? Windows.minimizedTooltip(app ? dock.nameFor(app) : "", win.title) : ""

  readonly property bool shown: index < group.visibleCount && !!win
  visible: shown
  enabled: !leaving && !group.folded && group.unfold === 1
  Accessible.role: Accessible.Button
  Accessible.name: tooltip
  Accessible.ignored: !enabled
  Accessible.onPressAction: if (visible && enabled && dockWindow.shown && !dockWindow.fitFrozen) restore()

  function restore() {
    if (!win || leaving) return
    dockWindow.leaveIcon(tile)
    dock.restoreMinimized(win, dockWindow.monitorWs)
  }

  // ---- its place --------------------------------------------------------------------

  // 0 gone, 1 in place, at the pace of an icon in ui/Section.qml: a restored
  // window trades one for the other and the dock keeps its size all the way.
  property real grow: 1
  readonly property real length: dockWindow.cellSize * grow
  width: vertical ? dockWindow.cellWidth : length
  height: vertical ? length : dockWindow.cellHeight
  opacity: grow * (index < group.stacked ? 1 : group.unfold)

  // Folded, the cards of the row fan out as the stack, the rest behind its last.
  readonly property int layerIndex: Math.min(index, group.stacked - 1)
  readonly property real stackCenter: dockWindow.cellSide + group.small / 2 + layerIndex * group.step
  readonly property real shift: (stackCenter - (vertical ? y : x) - length / 2) * (1 - group.unfold)
  readonly property real rise: (layerIndex - (group.stacked - 1) / 2) * group.rise * (1 - group.unfold)
  readonly property real drift: (1 - grow) * Math.round(dockWindow.iconSize * 0.22)
  z: group.stacked - index
  transform: [
    Scale {
      origin.x: tile.dockWindow.cellWidth / 2
      origin.y: tile.dockWindow.cellHeight / 2
      xScale: (0.78 + 0.22 * tile.grow) * tile.group.cardScale
      yScale: xScale
    },
    Translate {
      // In the middle of its room as that opens and closes, settling in from the
      // screen or lifting back toward it.
      readonly property real offset: tile.dockWindow.iconOffset + tile.drift + tile.rise
      x: (tile.vertical ? 0 : (tile.width - tile.dockWindow.cellWidth) / 2 + tile.shift) + tile.dockWindow.inwardX * offset
      y: (tile.vertical ? (tile.height - tile.dockWindow.cellHeight) / 2 + tile.shift : 0) + tile.dockWindow.inwardY * offset
    }
  ]

  // Taking the row out of the model from within its own change can crash Qt.
  function forgetLater() {
    var w = dockWindow, k = key
    Qt.callLater(function() { if (w && w.ready) w.forgetMinimized(k) })
  }
  NumberAnimation {
    id: growth
    target: tile
    property: "grow"
    duration: tile.dock.duration(220)
    easing.type: Easing.OutCubic
    onFinished: if (tile.leaving && tile.grow === 0) tile.forgetLater()
  }
  function growTo(target) {
    if (dock.duration(220) > 0 && shown && !dockWindow.obscured) {
      growth.to = target
      growth.restart()
      return
    }
    growth.stop()
    grow = target
    if (leaving && target === 0) forgetLater()
  }
  onLeavingChanged: {
    if (leaving) dockWindow.leaveIcon(tile)
    growTo(leaving ? 0 : 1)
  }
  onShownChanged: if (leaving && !shown) forgetLater()
  Component.onCompleted: {
    if (leaving) { grow = 0; forgetLater() }
    else if (dock.animates && !dockWindow.obscured && (group.built || group.animateFirst)) {
      // The layout may not count this card yet, so it is not shown so far.
      grow = 0
      growth.to = 1
      growth.restart()
    }
  }
  Component.onDestruction: {
    if (counted) group.wanted--
    if (group.subject === tile) group.taken(tile, null)
    dockWindow.leaveIcon(tile)
  }

  // ---- its picture --------------------------------------------------------------------

  // What grabToImage gave; it lives as long as this does.
  property var picture: null
  property int tries: 0
  readonly property bool pictured: !!picture && thumbnail.status === Image.Ready
  readonly property var toplevel: win ? win.toplevel : null
  onToplevelChanged: { picture = null; tries = 0 }
  readonly property bool allowed: dock.config.minimizedPreviews
  onAllowedChanged: { picture = null; tries = 0 }
  readonly property bool wantsPicture: allowed && !leaving && shown && index < Windows.MINIMIZED_THUMBS
    && !!toplevel && !!win.monitor && !picture && tries < 2
  property bool counted: false
  onWantsPictureChanged: {
    if (counted === wantsPicture) return
    counted = wantsPicture
    group.wanted += counted ? 1 : -1
  }

  // ---- pointer -------------------------------------------------------------------------

  readonly property bool hovered: mouse.containsMouse && shown && enabled && !dockWindow.dragging
  readonly property string hoverStyle: hovered ? dock.config.hover : ""
  onHoveredChanged: {
    if (hovered) dockWindow.hoverIcon(tile, tooltip)
    else dockWindow.leaveIcon(tile)
  }

  // ---- drawing -------------------------------------------------------------------------

  LiftLayer {
    dockWindow: tile.dockWindow
    distance: tile.hoverStyle === "lift" ? Math.round(tile.dockWindow.iconSize * 0.18) : 0
    Loader {
      active: tile.hoverStyle === "glow"
      anchors.centerIn: art
      sourceComponent: Rectangle {
        width: art.width * 1.2
        height: width
        radius: width / 2
        color: tile.dock.ink.accent
        opacity: 0.28
      }
    }

    Item {
      id: art
      x: Math.round((tile.dockWindow.cellWidth - width) / 2)
      y: Math.round((tile.dockWindow.cellHeight - height) / 2)
      width: tile.dockWindow.iconSize
      height: width
      scale: tile.hoverStyle === "scale" ? 1.15 : 1
      transformOrigin: tile.dockWindow.popOrigin
      Behavior on scale { enabled: tile.dock.animates; ScaleAnimator { duration: tile.dock.duration(120); easing.type: Easing.OutCubic } }

      // The corners cut the picture and what stands in for it alike, but not the
      // icon on them. Software rendering can't mask.
      Rectangle {
        id: card
        anchors.centerIn: parent
        width: tile.group.card.width
        height: tile.group.card.height
        color: Commons.Color.background
        clip: true
        layer.enabled: tile.shown && tile.group.corners.layer.enabled
        layer.smooth: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: tile.group.corners
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1
        }

        // A small window with the app's icon, until there is a picture.
        Item {
          anchors.fill: parent
          visible: !tile.pictured || fade.running || thumbnail.opacity < 1
          Rectangle { anchors.fill: parent; color: Util.alpha(Commons.Color.foreground, 0.08) }
          Rectangle {
            width: parent.width
            height: Math.max(3, Math.round(parent.height * 0.16))
            color: Util.alpha(Commons.Color.foreground, 0.14)
          }
          SmoothIcon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Math.round(parent.height * 0.06)
            width: Math.max(10, Math.round(parent.height * 0.56))
            height: width
            source: tile.app ? tile.dock.iconFor(tile.app) : ""
          }
        }
        Image {
          id: thumbnail
          anchors.fill: parent
          source: tile.picture ? tile.picture.url : ""
          cache: false
          fillMode: Image.PreserveAspectCrop
          smooth: true
          mipmap: true
          opacity: tile.pictured ? 1 : 0
          Behavior on opacity {
            enabled: tile.dock.animates
            OpacityAnimator { id: fade; duration: tile.dock.duration(160) }
          }
        }
        Rectangle {
          anchors.fill: parent
          radius: tile.group.corners.radius
          color: "transparent"
          border.width: 1
          border.color: Util.alpha(Commons.Color.foreground, 0.25)
        }
      }

      Loader {
        active: tile.pictured && tile.app !== ""
        width: Math.max(12, Math.round(art.width * 0.44))
        height: width
        x: Math.min(art.width - width, Math.round(card.x + card.width - width * 0.72))
        y: Math.min(art.height - height, Math.round(card.y + card.height - height * 0.72))
        z: 2
        sourceComponent: SmoothIcon {
          anchors.fill: parent
          source: tile.dock.iconFor(tile.app)
        }
      }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onPressed: function(event) { if (tile.dockWindow.dragging) event.accepted = false }
    onClicked: function(event) {
      if (!tile.win || tile.leaving) return
      if (event.button === Qt.RightButton) tile.dockWindow.menus.openMinimized(tile, tile.win)
      else tile.restore()
    }
  }
}
