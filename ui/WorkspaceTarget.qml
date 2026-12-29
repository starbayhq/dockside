import QtQuick
import Quickshell.Hyprland
import qs.Commons
import "../core/Config.js" as Config
import "../core/Workspaces.js" as Workspaces

// Only loaded during an app drag. The number advertised at pickup stays
// fixed. If someone else takes it, withdraw the offer until the next drag.
Rectangle {
  id: target

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  readonly property var reserved: {
    const ids = new Set(dockWindow.sections.map(s => s.id))
    for (const ws of Hyprland.workspaces.values) if (ws) ids.add(ws.id)
    for (const w of dockWindow.minimized) ids.add(w.originWs)
    return ids
  }
  readonly property int block: dockWindow.block
  property int ws: 0
  Component.onCompleted: ws = Workspaces.nextWorkspace(block, reserved)
  onBlockChanged: withdraw()
  onReservedChanged: if (ws && reserved.has(ws)) withdraw()
  function withdraw() {
    // A new client can take the pointer, including the release. Don't
    // leave a drag waiting on the slot it took. Cancelling unloads us.
    if (dropTarget) Qt.callLater(dockWindow.cancelDrag)
    ws = 0
  }
  readonly property bool dropTarget: ws > 0 && dockWindow.inside(target, dockWindow.dragAt)
  readonly property string number: I18n.formatNumber(Workspaces.spaceSlot(ws))
  readonly property string caption: dock.t("drop.newWorkspace", number)
  Accessible.role: Accessible.StaticText
  Accessible.name: caption

  width: dockWindow.cellWidth
  height: dockWindow.cellHeight
  readonly property color accent: dockWindow.bare ? dock.theme.workspaceInk.accent : dock.ink.accent
  radius: Config.innerRadius(dock.radius, dockWindow.gap)
  color: dockWindow.bare ? dock.theme.workspaceFill : dock.theme.currentFill
  border.width: 1
  border.color: Util.alpha(accent, dropTarget ? 1 : 0.5)

  Text {
    visible: !target.dropTarget
    anchors.fill: parent
    anchors.margins: 2
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    text: "+" + target.number
    textFormat: Text.PlainText
    font.family: Look.fontFamily
    font.pixelSize: target.dockWindow.labelSize
    font.bold: true
    fontSizeMode: Text.Fit
    color: target.accent
  }
}
