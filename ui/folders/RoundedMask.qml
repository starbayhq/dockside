import QtQuick
import QtQuick.Effects

// Rounds the corners of a thumbnail. A file of its own, so that Qt loads its
// effects only for one.
Item {
  id: mask
  required property Image target
  required property Item owner

  Item {
    id: roundMask
    width: mask.target.width
    height: mask.target.height
    visible: false
    layer.enabled: true
    Rectangle {
      anchors.centerIn: parent
      width: mask.target.paintedWidth
      height: mask.target.paintedHeight
      radius: mask.owner.corner
    }
  }

  Component {
    id: maskEffect
    MultiEffect {
      maskEnabled: true
      maskSource: roundMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1
    }
  }

  Component.onCompleted: {
    target.layer.effect = maskEffect
    target.layer.enabled = true
  }
  Component.onDestruction: {
    if (target) {
      target.layer.enabled = false
      target.layer.effect = null
    }
  }
}
