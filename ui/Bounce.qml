import QtQuick

// The hop of an app asking for attention, as the macOS Dock does it: a few
// rounds, then still. It starts again only on a new ask; the warning color
// on the workspace label stays until the window is seen.
Item {
  id: bounce

  property bool active: false
  // 0 at rest, 1 at the top of a hop: the owner lifts its icon by it.
  property real hop: 0
  // The final pause outlasts the attention timer. Release the cached
  // card on landing so the timer can't cause a redraw during that pause.
  property int landed: 0
  readonly property bool inProgress: anim.running && landed < anim.loops

  onActiveChanged: if (active) anim.restart(); else anim.stop()
  Component.onCompleted: if (active) anim.restart()

  SequentialAnimation {
    id: anim
    loops: 3
    onStarted: bounce.landed = 0
    NumberAnimation { target: bounce; property: "hop"; to: 1; duration: 180; easing.type: Easing.OutQuad }
    NumberAnimation { target: bounce; property: "hop"; to: 0; duration: 260; easing.type: Easing.OutBounce }
    NumberAnimation { target: bounce; property: "hop"; to: 0.6; duration: 150; easing.type: Easing.OutQuad }
    NumberAnimation { target: bounce; property: "hop"; to: 0; duration: 220; easing.type: Easing.OutBounce }
    ScriptAction { script: ++bounce.landed }
    PauseAnimation { duration: 1000 }
    onStopped: bounce.hop = 0
  }
}
