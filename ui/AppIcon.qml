import QtQuick
import "../core/Windows.js" as Windows

// An app on its workspace: its icon and a dot for each window, a bar for the
// focused one. A click brings the app's next window forward, a right click its
// menu, a drag takes its windows to another workspace.
Item {
  id: icon

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  required property var ink
  required property string key
  // { key, windows }, null while the icon goes away.
  property var item: null
  required property int ws

  readonly property var windows: item ? item.windows : []
  // Hidden rows can keep their dots without watching Wayland focus.
  readonly property var marks: Windows.windowMarks(windows, !visible || !dockWindow.shown)
  // Wayland can clear focus just before Hyprland switches workspaces.
  // Let the outgoing mark shrink with the fold instead of painting an
  // extra frame first. A new focus always shows immediately, even if it
  // returns to this icon before the queued call.
  property int focusedMark: -1
  function syncFocus() { focusedMark = marks.bar }
  onMarksChanged: {
    if (focusedMark >= 0 && marks.bar < 0) Qt.callLater(syncFocus)
    else syncFocus()
  }
  Component.onCompleted: syncFocus()

  readonly property int size: dockWindow.iconSize
  width: dockWindow.cellWidth
  height: dockWindow.cellHeight

  // Not under a folded stack, where a MouseArea still notices the pointer.
  readonly property bool hovered: mouse.containsMouse && enabled && !dockWindow.dragging
  readonly property string hoverStyle: hovered ? dock.config.hover : ""
  onHoveredChanged: if (hovered) dockWindow.hoverIcon(icon, mouse.Accessible.name); else dockWindow.leaveIcon(icon)

  // One of its windows asked for attention and has not been seen since: "pulse"
  // at first, then only marked.
  readonly property string attention: dock.config.attention
  readonly property string urgency: attention !== "off" && windows.length ? Windows.windowUrgency(windows, dock.urgent) : ""
  readonly property bool lively: visible && dock.animates && dockWindow.shown
  readonly property bool pulses: urgency !== "" && attention === "pulse"

  Lazy {
    id: bounce
    wanted: icon.urgency !== "" && icon.attention === "bounce" && icon.lively
    file: Qt.resolvedUrl("Bounce.qml")
    values: ({ active: true })
  }
  readonly property bool bouncing: !!bounce.item?.inProgress
  readonly property real hop: bounce.item ? bounce.item.hop : 0
  readonly property int lift: (hoverStyle === "lift" ? Math.round(size * 0.18) : 0) + Math.round(size * 0.35 * hop)

  // Keep both layers in step even if a badge appears mid-lift. The
  // focus marks belong above the artwork and below the badges.
  property Item hoverParent: null
  readonly property Item artParent: hoverParent || (urgency === "pulse" && dockWindow.pulseIcon === icon ? dockWindow.artLayer : icon)
  readonly property bool animateLift: lively && hop === 0
  component Raised: LiftLayer {
    parent: icon.artParent
    dockWindow: icon.dockWindow
    distance: icon.lift
    animate: icon.animateLift
  }
  Raised {
    Loader {
      active: (icon.pulses && icon.visible) || icon.hoverStyle === "glow"
      anchors.centerIn: image
      sourceComponent: Rectangle {
        id: glow
        width: icon.size * 1.2
        height: width
        radius: width / 2
        color: icon.pulses ? icon.ink.warning : icon.ink.accent
        readonly property real resting: icon.pulses ? 0.3 : 0.28
        opacity: resting
        // SineCurve goes up and back in one render-thread animation.
        // Bounce can share this hover glow without pulsing it.
        OpacityAnimator {
          target: glow
          from: 0.15
          to: 0.45
          duration: 1200
          easing.type: Easing.SineCurve
          running: icon.pulses && icon.urgency === "pulse" && icon.lively
          loops: Animation.Infinite
          // The animator writes back the last opacity. A warning can settle
          // or turn into an ordinary hover without unloading this glow.
          onRunningChanged: if (!running) glow.opacity = Qt.binding(function() { return glow.resting })
        }
      }
    }
    SmoothIcon {
      id: image
      pixels: icon.dockWindow.pixels
      anchors.centerIn: parent
      width: icon.size
      height: icon.size
      source: icon.dock.iconFor(icon.key)
      opacity: icon.dockWindow.pickup?.key === icon.key && icon.dockWindow.pickup.ws === icon.ws ? 0.25 : 1
      scale: icon.hoverStyle === "scale" ? 1.15 : 1
      transformOrigin: icon.dockWindow.popOrigin
      anchors.horizontalCenterOffset: icon.dockWindow.iconOffset * icon.dockWindow.inwardX
      anchors.verticalCenterOffset: icon.dockWindow.iconOffset * icon.dockWindow.inwardY
      // Only the image scales. The badge, hit target and focus marks stay put.
      Behavior on scale { enabled: icon.lively; ScaleAnimator { duration: icon.dock.duration(120); easing.type: Easing.OutCubic } }
      Behavior on opacity { enabled: icon.lively; OpacityAnimator { duration: icon.dock.duration(160) } }
    }
  }

  // The coding agent in its windows: its state on a badge, and its own icon in
  // the corner, unless the app is that agent.
  readonly property var agent: dock.agentSummary(windows)
  Raised {
    z: 2
    Loader {
      active: !!icon.agent.agent && icon.key !== "omarchy-agent-" + icon.agent.agent && icon.key !== "org.omarchy." + icon.agent.agent
      x: image.x - width * 0.2
      y: image.y + image.height - height * 0.8
      width: Math.round(icon.size * 0.46)
      height: width
      sourceComponent: SmoothIcon {
        anchors.fill: parent
        source: icon.dock.agentLogo(icon.agent.agent)
      }
    }
    Loader {
      active: icon.agent.state !== ""
      x: image.x + image.width - width * 0.7
      y: image.y - height * 0.3
      sourceComponent: AgentBadge {
        state: icon.agent.state
        count: icon.agent.count
        size: Math.round(icon.size * 0.42)
        motion: icon.lively
      }
    }
  }

  // The origin is the center of the first mark. Qt keeps it centered as
  // it grows. Only a second mark or a launch can shift that center.
  Item {
    id: dots
    parent: icon.artParent
    z: 1
    readonly property bool vertical: icon.dockWindow.vertical
    readonly property int dot: icon.dockWindow.spacing.dot
    readonly property int barLength: 10
    readonly property real cross: icon.dockWindow.leading ? icon.dockWindow.indicatorMargin
      : icon.dockWindow.slotSize - icon.dockWindow.indicatorMargin - dot
    readonly property real extra: tail.item ? tail.item.naturalLength + (icon.marks.count ? 3 : 0) : 0
    width: vertical ? dot : 0
    height: vertical ? 0 : dot
    x: vertical ? cross : (parent.width - extra) / 2
    y: vertical ? (parent.height - extra) / 2 : cross
    component Mark: Rectangle {
      id: mark
      required property int position
      readonly property bool bar: position === icon.focusedMark
      readonly property int goal: bar ? dots.barLength : dots.dot
      property real length: 0
      width: dots.vertical ? dots.dot : length
      height: dots.vertical ? length : dots.dot
      radius: icon.dock.radius > 0 ? dots.dot / 2 : 0
      color: bar ? icon.ink.accent : icon.ink.text
      onGoalChanged: {
        if (!length) { length = goal; return }
        resize.stop()
        if (position === 0 && caps.visible) length = caps.item.stop()
        if (!icon.lively || goal === length) length = goal
        else if (position === 0 && caps.canSlide()) {
          caps.active = true
          caps.item.move(length, goal)
          length = goal
        } else {
          resize.to = goal
          resize.duration = icon.dock.duration(160)
          resize.start()
        }
      }
      // A launch, second window or fold can arrive mid-transition. Complete
      // only the remaining part of the cubic curve on the ordinary mark.
      function resume(slide) {
        const size = slide.stop()
        if (!icon.lively || size === goal) return
        length = size
        resize.to = goal
        resize.duration = slide.remaining(size)
        resize.start()
      }
      NumberAnimation {
        id: resize
        target: mark
        property: "length"
        easing.type: Easing.OutCubic
      }
    }
    Mark {
      id: first
      position: 0
      visible: icon.marks.count > 0 && !caps.visible
      anchors.centerIn: parent
      anchors.alignWhenCentered: false
    }

    // Move two fixed-radius ends on the render thread. Clip each one at
    // the center and leave a pixel outside its rounded edge for antialiasing.
    // Grouped marks need the real length each frame for the following dots.
    Loader {
      id: caps
      // Only an icon that has animated alone needs the extra rectangles.
      active: false
      function canSlide() {
        return icon.lively && icon.enabled && icon.scale === 1 && !tail.active && icon.marks.count === 1
          && Number.isInteger(icon.dockWindow.pixelScale)
          && (icon.dockWindow.cellSize * icon.dockWindow.pixelScale) % 2 === 0
      }
      // Only marks that use the two ends need to keep watching
      // for a fold, a second window or a scale change.
      readonly property bool solo: active && canSlide()
      visible: !!item && item.moving
      onSoloChanged: if (!solo && item && item.moving) first.resume(item)
      sourceComponent: Item {
        id: slide
        readonly property int halfWidth: dots.barLength / 2 + 1
        x: dots.vertical ? dots.dot / 2 : 0
        y: dots.vertical ? 0 : dots.dot / 2
        readonly property bool moving: motion.running
        rotation: dots.vertical ? 90 : 0
        function move(from, to) {
          motion.startSize = from
          motion.endSize = to
          left.bar.x = halfWidth - from / 2
          right.bar.x = from / 2 - dots.barLength
          motion.start()
        }
        // Stopping writes back the actual rendered position, including
        // when focus reverses before the ends have reached their targets.
        function stop() {
          motion.stop()
          return (halfWidth - left.bar.x) * 2
        }
        function remaining(size) {
          const fraction = (motion.endSize - size) / (motion.endSize - motion.startSize)
          return Math.round(icon.dock.duration(160) * Math.cbrt(Math.abs(fraction)))
        }
        component Half: Item {
          property alias bar: part
          clip: true
          y: -dots.dot / 2 - 1
          width: slide.halfWidth
          height: dots.dot + 2
          Rectangle {
            id: part
            y: 1
            width: dots.barLength
            height: dots.dot
            radius: first.radius
            color: first.color
          }
        }
        Half { id: left; x: -width }
        Half { id: right }
        ParallelAnimation {
          id: motion
          property real startSize
          property real endSize
          XAnimator {
            target: left.bar
            from: slide.halfWidth - motion.startSize / 2
            to: slide.halfWidth - motion.endSize / 2
            duration: icon.dock.duration(160)
            easing.type: Easing.OutCubic
          }
          XAnimator {
            target: right.bar
            from: motion.startSize / 2 - dots.barLength
            to: motion.endSize / 2 - dots.barLength
            duration: icon.dock.duration(160)
            easing.type: Easing.OutCubic
          }
        }
      }
    }
    Loader {
      id: tail
      readonly property bool launching: icon.dock.isLaunching(icon.key)
      active: icon.marks.count > 1 || launching
      readonly property real offset: active && icon.marks.count ? first.length / 2 + 3 : 0
      x: dots.vertical ? 0 : offset
      y: dots.vertical ? offset : 0
      sourceComponent: DockRow {
        vertical: dots.vertical
        spacing: 3
        Mark { position: 1; visible: icon.marks.count > 1 }
        Mark { position: 2; visible: icon.marks.count > 2 }
        Loader {
          active: tail.launching
          visible: active
          sourceComponent: LaunchDot { dockWindow: icon.dockWindow }
        }
      }
    }
  }

  IconMouse {
    id: mouse
    dockWindow: icon.dockWindow
    Accessible.name: icon.dock.nameFor(icon.key)
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    onPicked: if (icon.item) icon.dock.activate(icon.item)
    onNewWindow: if (icon.item) icon.dock.launch(icon.key)
    onMenu: if (icon.item) icon.dockWindow.menus.openApp(icon, icon.item, icon.ws)
    onPickedUp: function(at) { icon.dockWindow.startDrag(at, { key: icon.key, ws: icon.ws, windows: icon.windows }) }
  }
}
