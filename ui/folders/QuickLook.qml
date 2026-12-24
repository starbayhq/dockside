import QtQuick
import Quickshell.Io
import qs.Commons
import ".."
import "../../core/Folders.js" as Folders
import "../../services"

// Space over a file in a folder popup shows it here: a picture at size, the
// start of a text file or else the file's icon, with its name and size. Space
// or Escape closes it.
Card {
  id: look

  required property var files
  property var entry: null
  // Room it may take.
  property real maxW: 600
  property real maxH: 400

  readonly property string kind: Folders.lookKind(entry)
  readonly property string folder: entry ? entry.path.slice(0, entry.path.lastIndexOf("/")) || "/" : ""
  property string preview: ""
  property var excerpt: null
  readonly property bool isText: excerpt !== null
  readonly property bool imageOk: preview !== "" && image.status === Image.Ready
  readonly property int pad: Look.px(12) + borderTop
  readonly property real captionH: caption.implicitHeight + Look.px(10)
  readonly property real innerW: Math.max(0, maxW - pad * 2)
  readonly property real innerH: Math.max(0, maxH - pad * 2 - captionH)

  // Coalesce pointer movement and invalidate an old read immediately.
  onEntryChanged: {
    reader.submit(null)
    preview = ""
    excerpt = null
    delay.restart()
  }
  Timer {
    id: delay
    interval: 70
    onTriggered: {
      if (!look.kind) return
      var e = look.entry
      reader.submit(Folders.previewCommand(look.files.previewScript, look.folder, [e.name, e.key, look.kind], true))
    }
  }

  function human(bytes) {
    var units = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while (bytes >= 1000 && i < units.length - 1) { bytes /= 1000; i++ }
    return (i ? bytes.toFixed(bytes < 10 ? 1 : 0) : bytes) + " " + units[i]
  }

  visible: entry !== null && innerW > 0 && innerH > 0
  color: Look.opaque

  // Pictures keep their aspect, at most their own size; text and icons
  // take a page-like box.
  readonly property real artW: imageOk && image.implicitWidth > 0
    ? Math.min(innerW, image.implicitWidth, image.implicitHeight > 0 ? innerH * image.implicitWidth / image.implicitHeight : innerW)
    : Math.min(innerW, isText ? 560 : 160)
  readonly property real artH: imageOk && image.implicitWidth > 0
    ? artW * image.implicitHeight / image.implicitWidth
    : Math.min(innerH, isText ? 420 : 160)

  width: Math.max(artW, Math.min(innerW, caption.implicitWidth)) + pad * 2
  height: artH + captionH + pad * 2

  Item {
    id: art
    x: (look.width - look.artW) / 2
    y: look.pad
    width: look.artW
    height: look.artH
    clip: true

    Image {
      id: image
      anchors.fill: parent
      visible: look.imageOk
      source: look.preview
      sourceSize: Qt.size(Math.round(look.maxW * 2), Math.round(look.maxH * 2))
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      cache: false
      smooth: true
      mipmap: true
    }

    Text {
      anchors.fill: parent
      visible: look.isText
      text: look.excerpt || ""
      textFormat: Text.PlainText
      wrapMode: Text.NoWrap
      color: Look.foreground
      font.family: "monospace"
      font.pixelSize: Style.font.body
    }

    Image {
      anchors.centerIn: parent
      visible: !look.imageOk && !look.isText
      width: Math.min(128, parent.width, parent.height)
      height: width
      source: look.entry ? look.files.kindIcon(look.entry) : ""
      sourceSize: Qt.size(256, 256)
      fillMode: Image.PreserveAspectFit
    }
  }

  Label {
    id: caption
    anchors.horizontalCenter: parent.horizontalCenter
    y: art.y + art.height + Look.px(8)
    width: Math.min(implicitWidth, look.innerW)
    text: look.entry ? Folders.fileLabel(look.entry.name) + (look.entry.dir ? "" : "  ·  " + look.human(look.entry.size)) : ""
    elide: Text.ElideMiddle
    size: Style.font.bodySmall
    opacity: 0.6
  }

  // Only a downscaled PNG or a bounded plain-text excerpt enters QML.
  Worker {
    id: reader
    stdout: StdioCollector { id: out; waitForEnd: true }
    onDone: function(ok) {
      if (!ok || !look.entry) return
      if (out.text.trim() === "stale") {
        look.files.dirty(look.folder)
      } else if (look.kind === "image" && out.text.trim() === look.entry.key) {
        look.preview = Folders.fileUrl(look.files.thumbDir + "look-" + look.entry.key + ".png")
      } else if (look.kind === "text" && out.text.length <= 196640) {
        try {
          var text = JSON.parse(out.text).text
          if (typeof text === "string" && text.length <= 32768) look.excerpt = text
        } catch (e) {}
      }
    }
  }
}
