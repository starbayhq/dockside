import QtQuick
import ".."

// A file's picture on the dock and in folder popups: its thumbnail, or a
// drawing of its kind.
Item {
  id: thumb

  required property var files
  // Null draws nothing.
  property var entry: null
  property alias sourceSize: image.sourceSize
  property bool cache: true
  // On the dock itself, drawn on lighter paper.
  property bool onDock: false

  // Removing the last folder can unload Files before its delegates retire.
  readonly property string thumbnail: entry && files ? files.thumbnail(entry) : ""
  property bool failed: false
  onThumbnailChanged: failed = false
  readonly property bool pictured: thumbnail !== "" && !failed
  // What a drag of it shows.
  readonly property string source: !entry || !files ? "" : pictured ? thumbnail : files.kindIcon(entry, onDock)

  Image {
    id: image
    anchors.fill: parent
    source: thumb.source
    onStatusChanged: if (status === Image.Error && thumb.pictured) thumb.failed = true
    sourceSize.width: 128
    sourceSize.height: 128
    fillMode: Image.PreserveAspectFit
    // A hundred thumbnails would push everything else out of Qt's cache, while
    // the drawings are the same for every file of a kind.
    cache: thumb.cache || !thumb.pictured
    asynchronous: thumb.pictured
    smooth: true
    mipmap: true
  }

  // The drawings have round corners already, and software rendering can't mask.
  readonly property real corner: files ? files.radius * width / 128 : 0
  Lazy {
    wanted: thumb.corner > 0 && thumb.pictured && image.status === Image.Ready && GraphicsInfo.api !== GraphicsInfo.Software
    file: Qt.resolvedUrl("RoundedMask.qml")
    values: ({ target: image, owner: thumb })
  }
}
