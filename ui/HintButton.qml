import QtQuick
import qs.Commons

// A button with the key that does the same: quiet in a footer, outlined on its
// own, and with a stronger fill for the first choice of a card.
Rectangle {
  id: button

  property string title: ""
  property string key: ""
  property real maxWidth: Infinity
  property bool outlined: false
  property bool primary: false
  // Marks the current one of several.
  property bool chosen: false
  signal clicked()

  // One that stands on its own can be reached with Tab. The others name a key
  // that already does the same.
  activeFocusOnTab: outlined
  Keys.onPressed: function(event) {
    if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].indexOf(event.key) < 0) return
    event.accepted = true
    if (!event.isAutoRepeat) button.clicked()
  }
  Accessible.role: Accessible.Button
  Accessible.name: title
  Accessible.checked: chosen
  Accessible.onPressAction: if (visible && enabled) button.clicked()
  FocusRing {}

  readonly property int padding: Look.px(outlined ? 10 : 6)
  readonly property real capRoom: key ? cap.width + (title ? row.spacing : 0) : 0
  readonly property real naturalWidth: Math.ceil(label.implicitWidth) + capRoom + padding * 2
  implicitWidth: Math.min(maxWidth, naturalWidth)
  implicitHeight: Look.px(28)
  radius: Math.min(Style.cornerRadius, height / 2)
  readonly property real rest: primary ? 0.14 : chosen ? 0.12 : outlined ? 0.06 : 0
  color: Util.alpha(Look.foreground, rest + (!enabled ? 0 : pointer.pressed ? 0.14 : pointer.containsMouse ? 0.08 : 0))
  border.width: outlined ? 1 : 0
  border.color: chosen ? Look.accent : Util.alpha(Look.foreground, primary ? 0.25 : 0.15)
  opacity: enabled ? 1 : 0.4

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Look.px(8)
    Label {
      id: label
      anchors.verticalCenter: parent.verticalCenter
      visible: text !== ""
      width: Math.min(Math.ceil(implicitWidth), Math.max(0, button.width - button.padding * 2))
      size: button.outlined ? Style.font.body : Style.font.bodySmall
      text: button.title
      elide: Text.ElideRight
    }
    KeyHint {
      id: cap
      anchors.verticalCenter: parent.verticalCenter
      // On a narrow card, keep the action's name before its key hint.
      visible: button.key !== "" && button.naturalWidth <= button.maxWidth
      key: button.key
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: button.clicked()
  }
}
