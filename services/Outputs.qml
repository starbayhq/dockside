import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import "../core/Previews.js" as Previews

// Which displays may be captured right now. Asking a sleeping or locked display
// for a frame has crashed Hyprland, so a preview waits for a fresh answer from
// it, and that answer only counts for a moment.
Item {
  id: outputs

  // How many views show pictures of windows; nothing is asked without one.
  property int viewers: 0
  property bool locked: false
  // { name: id } of the displays that are on, while the session is unlocked.
  property var awake: ({})
  readonly property bool active: viewers > 0 && !locked

  function mayCapture(monitor) {
    return !!monitor && !!monitor.name && outputs.awake[monitor.name] === monitor.id
  }

  function forget() {
    expiry.stop()
    // An answer still on its way describes the state before this.
    request.stale = true
    if (Object.keys(outputs.awake).length) outputs.awake = ({})
  }
  onActiveChanged: { outputs.forget(); if (active) request.send() }

  Timer { running: outputs.active; interval: 500; repeat: true; onTriggered: request.send() }
  Timer { id: expiry; interval: 1500; onTriggered: outputs.forget() }

  Connections {
    target: outputs.active ? Hyprland : null
    function onRawEvent(event) {
      if (event.name !== "dpms" && event.name.indexOf("monitor") !== 0) return
      outputs.forget()
      request.send()
    }
  }

  // The same report as `hyprctl -j monitors`, without starting hyprctl.
  Socket {
    id: request
    path: Hyprland.requestSocketPath
    property string reply: ""
    property bool stale: false
    property bool again: false
    function send() {
      if (connected) { again = again || stale; return }
      reply = ""
      stale = false
      again = false
      connected = true
    }
    // Hyprland hangs up after its answer, which Quickshell would log as an error,
    // so hang up first.
    parser: SplitParser {
      splitMarker: ""
      onRead: function(data) {
        request.reply += data
        if (/\]\s*$/.test(data)) request.connected = false
      }
    }
    onConnectedChanged: {
      if (connected) { write("j/monitors"); flush(); return }
      if (!stale && outputs.active) {
        var next = Previews.awakeOutputs(reply)
        if (JSON.stringify(next) !== JSON.stringify(outputs.awake)) outputs.awake = next
        expiry.restart()
      }
      reply = ""
      if (again && outputs.active) Qt.callLater(send)
    }
  }
}
