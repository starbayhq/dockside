import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "../core/Agents.js" as Agents
import "../core/Icons.js" as Icons

// The menu of a right click, whose rows are in ui/Menus.qml. Keys work as in any
// menu, and Left and Right also close and open a group or a submenu.
Card {
  id: menu
  objectName: "docksideMenu"
  Accessible.role: Accessible.PopupMenu

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  readonly property var menus: dockWindow.menus
  readonly property var entries: menus.entries
  property real maxWidth: 1000
  property real maxHeight: 1000

  // ---- the selected row -------------------------------------------------------------

  property int currentIndex: -1
  // Groups that are folded, by id.
  property var folded: ({})
  function isHidden(entry) { return !!entry.parentGroup && menu.folded[entry.parentGroup] === true }
  function usable(entry) { return !!entry && entry.header === undefined && !isHidden(entry) }

  function reset() {
    folded = ({})
    var index = entries.findIndex(function(e) { return e.defaultAction === true })
    currentIndex = index >= 0 ? index : entries.findIndex(function(e) { return usable(e) && !e.toggle })
    rowsView.contentY = 0
    gate.reset()
    Qt.callLater(menu.reveal)
  }
  onEntriesChanged: reset()
  Component.onCompleted: { reset(); forceActiveFocus() }

  onCurrentIndexChanged: Qt.callLater(menu.reveal)
  function reveal() {
    var row = rows.itemAt(currentIndex)
    if (!row) return
    column.forceLayout()
    // With the title above it, when there is room.
    var above = rows.itemAt(currentIndex - 1)
    var top = above && above.header && row.height + above.height <= rowsView.height ? above.y : row.y
    if (top < rowsView.contentY) rowsView.contentY = top
    else if (row.y + row.height > rowsView.contentY + rowsView.height) rowsView.contentY = row.y + row.height - rowsView.height
  }
  function step(by, start, inView) {
    var n = entries.length, index = start < 0 && by < 0 ? n : start, nearest = -1
    for (var i = 0; i < n; i++) {
      index = (index + by + n) % n
      if (!usable(entries[index])) continue
      if (inView) {
        const row = rows.itemAt(index)
        if (!row) continue
        const y = row.y - rowsView.contentY
        if (by > 0 ? y + row.height <= 0 : y >= rowsView.height) continue
        if (nearest < 0) nearest = index
        if (y < 0 || y + row.height > rowsView.height) continue
      }
      select(index)
      return
    }
    // A very short view may hold only a heading or part of a row.
    if (nearest >= 0) select(nearest)
  }
  function select(index) {
    if (rowsView.moving) rowsView.cancelFlick()
    gate.reset()
    currentIndex = index
    Qt.callLater(menu.reveal)
  }
  // Headings take space, folded rows take none. Move by the height of
  // the view, keeping a row in common between two consecutive pages.
  function page(by) {
    column.forceLayout()
    const start = rows.itemAt(currentIndex)
    if (!start) { step(-by, -1, true); return }
    var target = currentIndex
    for (var i = currentIndex + by; i >= 0 && i < entries.length; i += by) {
      if (!usable(entries[i])) continue
      if (target !== currentIndex && Math.abs(rows.itemAt(i).y - start.y) + start.height > rowsView.height) break
      target = i
    }
    select(target)
  }
  function fold(id, on) {
    var next = Object.assign({}, folded)
    next[id] = on
    folded = next
    gate.reset()
    Qt.callLater(menu.reveal)
  }

  function activate(index) {
    var entry = entries[index]
    if (!usable(entry)) return
    if (entry.toggle) { currentIndex = index; fold(entry.groupId, !folded[entry.groupId]) }
    else if (entry.submenu) menus.entries = menus.submenu(entries, index)
    else if (entry.back) { menus.entries = entry.back; currentIndex = entry.backIndex }
    else { menus.close(); entry.run() }
  }
  function back() {
    if (entries[0] && entries[0].back) activate(0)
    else menus.closeContext()
  }
  // After a manual scroll, resume at the nearest fully visible row.
  Keys.onUpPressed: step(-1, currentIndex, currentIndex < 0)
  Keys.onDownPressed: step(1, currentIndex, currentIndex < 0)
  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Home) step(1, -1)
    else if (event.key === Qt.Key_End) step(-1, -1)
    else if (event.key === Qt.Key_PageUp) page(-1)
    else if (event.key === Qt.Key_PageDown) page(1)
    else return
    event.accepted = true
  }
  Keys.onReturnPressed: activate(currentIndex)
  Keys.onEnterPressed: activate(currentIndex)
  Keys.onSpacePressed: activate(currentIndex)
  Keys.onEscapePressed: back()
  Keys.onRightPressed: {
    var entry = entries[currentIndex]
    if (entry && (entry.submenu || (entry.toggle && folded[entry.groupId]))) activate(currentIndex)
  }
  Keys.onLeftPressed: {
    var entry = entries[currentIndex]
    var group = !entry ? "" : entry.parentGroup || (entry.toggle && !folded[entry.groupId] ? entry.groupId : "")
    if (!group) { back(); return }
    currentIndex = entries.findIndex(function(e) { return e.toggle && e.groupId === group })
    fold(group, true)
  }

  // ---- size -----------------------------------------------------------------------------

  readonly property int margin: Look.menuMargin
  readonly property int rowHeight: Look.menuRowHeight
  // Where a row's glyph is centered and where its text starts.
  readonly property int glyphCenter: Look.px(19)
  readonly property int textStart: Look.px(36)
  readonly property int badge: Look.px(16)
  // By the widest text, never by the rows, which take the menu's width.
  readonly property real widest: {
    var w = 0
    for (var i = 0; i < column.children.length; i++) w = Math.max(w, column.children[i].wanted || 0)
    return w
  }
  readonly property real most: Math.min(maxWidth, Look.menuMaxWidth)
  width: Math.min(most, Math.max(Look.px(180), Math.ceil(widest)) + (margin + borderLeft) * 2)
  height: Math.min(maxHeight, column.implicitHeight + (margin + borderTop) * 2)

  // ---- rows ---------------------------------------------------------------------------------

  // Rows that come under a resting pointer must not take the selection.
  Ui.PointerMoveGate { id: gate; referenceItem: menu }

  // T3 Code's own mark for a project: a picture, an emoji or a letter.
  component ProjectBadge: Item {
    id: badge
    property var icon: null
    width: menu.badge
    height: menu.badge
    readonly property bool picture: !!icon && icon.kind === "png" && !!icon.url && image.status !== Image.Error
    readonly property bool emoji: !picture && !!icon && icon.kind === "emoji" && !!icon.emoji
    readonly property bool letters: !picture && !emoji && !!icon && !!icon.text
    readonly property color tone: letters ? Agents.t3ProjectColorHex(icon.color, Look.opaque) : "transparent"
    Image {
      id: image
      anchors.fill: parent
      visible: badge.picture
      source: badge.icon && badge.icon.kind === "png" && badge.icon.url ? badge.icon.url : ""
      sourceSize: Qt.size(width * 2, height * 2)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      mipmap: true
    }
    Rectangle {
      anchors.fill: parent
      visible: badge.letters
      radius: Math.min(Style.cornerRadius, Look.px(4))
      color: Util.alpha(badge.tone, 0.16)
    }
    Label {
      anchors.centerIn: parent
      visible: badge.emoji || badge.letters
      text: badge.emoji ? badge.icon.emoji : badge.letters ? badge.icon.text : ""
      color: badge.letters ? badge.tone : Look.foreground
      font.bold: badge.letters
      size: badge.width * (badge.emoji ? 0.84 : text.length === 1 ? 0.62 : 0.48)
    }
  }

  Flickable {
    id: rowsView
    anchors.fill: parent
    anchors.margins: menu.margin + menu.borderTop
    contentHeight: column.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    // Scrolling by hand takes over from the keyboard. Never leave
    // Enter pointing at a command that can scroll out of sight.
    onMovementStarted: menu.currentIndex = -1
    onHeightChanged: Qt.callLater(menu.reveal)

    Column {
      id: column
      width: rowsView.width
      Repeater {
        id: rows
        model: menu.entries
        delegate: Rectangle {
          id: row
          required property int index
          required property var modelData
          // A title for the rows under it, or a line when empty.
          readonly property bool header: modelData.header !== undefined
          readonly property bool line: header && !modelData.header
          readonly property bool toggle: !!modelData.toggle
          readonly property bool child: !!modelData.parentGroup
          readonly property bool folded: toggle && menu.folded[modelData.groupId] === true
          readonly property bool selected: index === menu.currentIndex && !header
          readonly property color ink: selected ? Look.selectedForeground : Look.foreground
          readonly property color mark: selected ? Look.selectedAccent : Look.accent
          // A focus or settings change moves only the mark, leaving the
          // rows, selection and scroll position intact.
          readonly property bool checked: modelData.toplevel
            ? modelData.toplevel === menu.dock.focusedWindow?.toplevel : !!modelData.checked?.()
          readonly property string meta: toggle ? modelData.count || "" : modelData.note || ""

          Accessible.role: header ? Accessible.StaticText : Accessible.MenuItem
          Accessible.ignored: line || !visible
          Accessible.name: label.text
          Accessible.selectable: !header
          Accessible.selected: selected
          Accessible.focused: selected && menu.activeFocus
          Accessible.checkable: !!modelData.toplevel || modelData.checked !== undefined
          Accessible.checked: checked
          Accessible.expandable: toggle
          Accessible.expanded: toggle && !folded
          Accessible.onPressAction: menu.activate(index)

          visible: !menu.isHidden(modelData)
          width: column.width
          height: !visible ? 0 : line ? Look.px(9) : header ? Look.px(index ? 30 : 26) : menu.rowHeight
          radius: Style.cornerRadius
          color: selected ? Look.selectedBackground : "transparent"

          Rectangle {
            visible: row.line
            y: Math.floor(parent.height / 2)
            width: parent.width
            height: 1
            color: Look.line
          }

          // From a group down to its rows.
          Rectangle {
            visible: row.child
            x: menu.glyphCenter
            width: 1
            height: row.modelData.tree === "last" ? parent.height / 2 : parent.height
            color: Look.edge
          }
          Rectangle {
            visible: row.child
            x: menu.glyphCenter
            y: Math.floor(parent.height / 2)
            width: Look.px(9)
            height: 1
            color: Look.edge
          }

          // What it is: chosen, a group, an agent's state or the kind of action.
          readonly property bool agent: !toggle && !!modelData.state
          readonly property string glyph: header ? "" : toggle ? "next" : modelData.icon || (checked ? "check" : "")
          TextMetrics { id: ink; font: glyph.font; text: glyph.text }
          Label {
            id: glyph
            // Wide glyphs run past their advance, so center what is drawn.
            x: menu.glyphCenter - Math.round(ink.tightBoundingRect.width / 2 + ink.tightBoundingRect.x)
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: Icons.glyph(row.glyph)
            color: row.glyph === "check" ? row.mark : row.ink
            opacity: row.glyph === "check" ? 1 : 0.75
            size: row.toggle ? Look.px(9) : Look.px(13)
            rotation: row.toggle && !row.folded ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: menu.dock.duration(120); easing.type: Easing.OutCubic } }
          }
          Loader {
            active: row.agent
            x: row.child ? menu.textStart : menu.glyphCenter - width / 2
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: AgentBadge {
              state: row.modelData.state
              size: Look.px(14)
              motion: menu.dock.animates
            }
          }
          Loader {
            active: row.toggle && !!row.modelData.projectIcon
            x: menu.textStart
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: ProjectBadge { icon: row.modelData.projectIcon }
          }

          Label {
            id: label
            visible: !row.line
            x: row.header ? Look.px(10) : menu.textStart + (row.child || (row.toggle && row.modelData.projectIcon) ? menu.badge + Look.px(8) : 0)
            y: row.header ? parent.height - height - Look.px(6) : Math.round((parent.height - height) / 2)
            width: Math.max(0, parent.width - x - (side.visible ? side.width + Look.px(12) : 0) - Look.px(10))
            elide: Text.ElideRight
            size: row.header ? Style.font.caption : Style.font.body
            text: row.header ? row.modelData.header : row.modelData.text
            color: row.ink
            opacity: row.header ? 0.5 : 1
            font.weight: row.header || row.toggle ? Font.DemiBold : Font.Normal
          }
          readonly property real wanted: line ? 0 : label.x + label.implicitWidth + (side.visible ? side.width + Look.px(12) : 0) + Look.px(10)

          Row {
            id: side
            anchors.right: parent.right
            anchors.rightMargin: Look.px(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Look.px(6)
            visible: !row.header && (row.meta !== "" || !!row.modelData.submenu || (row.checked && row.glyph !== "check") || (row.folded && !!row.modelData.state))
            Loader {
              active: row.folded && !!row.modelData.state
              visible: active
              anchors.verticalCenter: parent.verticalCenter
              sourceComponent: AgentBadge { state: row.modelData.state; size: Look.px(12); motion: menu.dock.animates }
            }
            Loader {
              active: !row.toggle && !row.child && !!row.modelData.projectIcon && row.meta !== ""
              visible: active
              anchors.verticalCenter: parent.verticalCenter
              sourceComponent: ProjectBadge { icon: row.modelData.projectIcon }
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              visible: text !== ""
              width: Math.min(implicitWidth, menu.most / 3)
              elide: Text.ElideRight
              size: Style.font.bodySmall
              text: row.meta
              color: row.ink
              opacity: row.selected ? 0.65 : 0.55
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              visible: text !== ""
              text: row.modelData.submenu ? Icons.glyph("next") : row.checked && row.glyph !== "check" ? Icons.glyph("check") : ""
              color: row.modelData.submenu ? row.ink : row.mark
              opacity: row.modelData.submenu ? 0.55 : 1
              size: row.modelData.submenu ? Look.px(9) : Look.px(12)
            }
          }

          MouseArea {
            id: pointer
            anchors.fill: parent
            enabled: !row.header
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: function(event) { if (gate.moved(pointer, event)) menu.currentIndex = row.index }
            onClicked: menu.activate(row.index)
          }
        }
      }
    }
  }

  readonly property Item selectedRow: rows.count ? rows.itemAt(currentIndex) : null
  Fade { view: rowsView; over: menu.color; selection: menu.selectedRow; atTop: true }
  Fade { view: rowsView; over: menu.color; selection: menu.selectedRow }
}
