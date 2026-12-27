import QtQuick

// The extra mark while an app starts. At the front, the same dot stays
// steady if the app is open on another display.
Rectangle {
  id: dot
  required property var dockWindow
  property bool launching: true
  width: dockWindow.spacing.dot
  height: width
  radius: dockWindow.dock.radius > 0 ? width / 2 : 0
  color: launching ? dockWindow.dock.ink.accent : dockWindow.dock.ink.text
  OpacityAnimator {
    target: dot
    from: 1
    to: 0.3
    duration: 1000
    easing.type: Easing.SineCurve
    running: dot.launching && dot.visible && dot.dockWindow.shown && dot.dockWindow.dock.animates
    loops: Animation.Infinite
    onRunningChanged: if (!running) dot.opacity = 1
  }
}
