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
  property bool solo: false
  signal dismissed()

  readonly property string kind: Folders.lookKind(entry)
  readonly property string folder: entry ? entry.path.slice(0, entry.path.lastIndexOf("/")) || "/" : ""
  property string preview: ""
  property var excerpt: null
  property var bookmark: null
  readonly property bool isText: excerpt !== null
  readonly property bool imageOk: preview !== "" && image.status === Image.Ready
  readonly property int pad: Look.px(12) + borderTop
  readonly property real captionH: (solo ? closeButton.height : caption.implicitHeight) + Look.px(10)
  readonly property real innerW: Math.max(0, maxW - pad * 2)
  readonly property real innerH: Math.max(0, maxH - pad * 2 - captionH)

  // Coalesce pointer movement and invalidate an old read immediately.
  onEntryChanged: {
    reader.submit(null)
    settled.stop()
    if (Folders.lookKind(entry) !== "text" || entry.path !== watch.path) bookmark = null
    else if (isText && page.contentY > 0) bookmark = { text: excerpt, y: page.contentY }
    // Re-arm even for a replacement at the same path. A large file can
    // shrink below the preview limit before the reader's delay expires.
    watch.path = ""
    if (entry?.key) watch.path = entry.path
    page.cancelFlick()
    page.contentY = 0
    preview = ""
    excerpt = null
    delay.restart()
  }
  Timer {
    id: delay
    interval: 70
    onTriggered: {
      if (!look.kind || !look.files) return
      var e = look.entry
      reader.submit(Folders.previewCommand(look.files.previewScript, look.folder, [e.name, e.key, look.kind], true))
    }
  }

  // The directory watch misses writes in place. Watch only the file
  // being previewed, leaving all reads to the bounded preview worker.
  FileView {
    id: watch
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: settled.restart()
  }
  // Let a burst of writes finish before asking for a new file version.
  Timer {
    id: settled
    interval: 150
    onTriggered: if (look.files && watch.path === look.entry?.path) look.files.dirty(look.folder)
  }

  function scrollText(key) {
    if (!isText) return false
    const step = Math.max(1, page.height - Style.font.body * 2)
    let top = page.contentY
    if (key === Qt.Key_PageDown) top += step
    else if (key === Qt.Key_PageUp) top -= step
    else if (key === Qt.Key_Home) top = 0
    else if (key === Qt.Key_End) top = page.contentHeight
    else return false
    page.cancelFlick()
    Util.clampContentY(page, top)
    return true
  }

  function human(bytes) {
    var units = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while (bytes >= 1000 && i < units.length - 1) { bytes /= 1000; i++ }
    return (i ? bytes.toFixed(bytes < 10 ? 1 : 0) : bytes) + " " + units[i]
  }

  visible: entry !== null && innerW > 0 && innerH > 0
  color: Look.opaque
  Accessible.role: Accessible.Dialog
  Accessible.name: caption.text

  // Pictures keep their aspect, at most their own size; text and icons
  // take a page-like box.
  readonly property real artW: imageOk && image.implicitWidth > 0
    ? Math.min(innerW, image.implicitWidth, image.implicitHeight > 0 ? innerH * image.implicitWidth / image.implicitHeight : innerW)
    : Math.min(innerW, isText ? 560 : 160)
  readonly property real artH: imageOk && image.implicitWidth > 0
    ? artW * image.implicitHeight / image.implicitWidth
    : Math.min(innerH, isText ? 420 : 160)

  width: solo ? maxW : Math.max(artW, Math.min(innerW, caption.implicitWidth)) + pad * 2
  height: solo ? maxH : artH + captionH + pad * 2

  Item {
    id: art
    x: (look.width - look.artW) / 2
    y: look.pad + (look.solo ? (look.innerH - height) / 2 : 0)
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

    Flickable {
      id: page
      anchors.fill: parent
      visible: look.isText
      contentWidth: width
      contentHeight: note.visible ? note.y + note.height : body.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      flickableDirection: Flickable.VerticalFlick
      Text {
        id: body
        width: page.width
        text: look.excerpt || ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Look.foreground
        font.family: "monospace"
        font.pixelSize: Style.font.body
        Accessible.role: Accessible.StaticText
        Accessible.name: text
      }
      Label {
        id: note
        visible: look.isText && (!look.excerpt || look.entry?.size > 32768)
        width: page.width
        y: look.excerpt ? body.implicitHeight + Look.px(12) : Math.max(0, (page.height - height) / 2)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        size: Style.font.bodySmall
        opacity: 0.7
        text: !visible || !look.files ? "" : look.excerpt
          ? look.files.dock.t("folder.excerpt") : look.files.dock.t("folder.emptyFile")
        Accessible.role: Accessible.StaticText
        Accessible.name: text
      }
    }

    Image {
      anchors.centerIn: parent
      visible: !look.imageOk && !look.isText
      width: Math.min(128, parent.width, parent.height)
      height: width
      source: look.entry && look.files ? look.files.kindIcon(look.entry) : ""
      sourceSize: Qt.size(256, 256)
      fillMode: Image.PreserveAspectFit
    }
  }

  Rectangle {
    visible: page.visible && page.contentHeight > page.height + 1
    x: art.x + art.width + Look.px(4)
    y: art.y + (page.height - height) * page.contentY / Math.max(1, page.contentHeight - page.height)
    width: 3
    height: Math.max(12, page.height * page.visibleArea.heightRatio)
    radius: Math.min(Style.cornerRadius, 1.5)
    color: Util.alpha(Look.foreground, 0.3)
  }

  Label {
    id: caption
    x: look.solo ? look.pad : (parent.width - width) / 2
    y: look.solo ? closeButton.y + (closeButton.height - height) / 2 : art.y + art.height + Look.px(8)
    width: look.solo ? Math.max(0, closeButton.x - x - Look.px(8)) : Math.min(implicitWidth, look.innerW)
    text: look.entry ? Folders.fileLabel(look.entry.name) + (look.entry.dir ? "" : "  ·  " + look.human(look.entry.size)) : ""
    elide: Text.ElideMiddle
    size: Style.font.bodySmall
    opacity: 0.6
  }

  HintButton {
    id: closeButton
    visible: look.solo
    x: parent.width - width - look.pad
    y: parent.height - height - look.pad
    maxWidth: look.innerW / 2
    title: look.files ? look.files.dock.t("menu.close") : ""
    key: "Esc"
    onClicked: look.dismissed()
  }

  // Only a downscaled PNG or a bounded plain-text excerpt enters QML.
  Worker {
    id: reader
    stdout: StdioCollector { id: out; waitForEnd: true }
    onDone: function(ok) {
      if (!ok || !look.entry || !look.files) { look.bookmark = null; return }
      if (out.text.trim() === "stale") {
        look.files.dirty(look.folder)
        return
      } else if (look.kind === "image" && out.text.trim() === look.entry.key) {
        look.preview = Folders.fileUrl(look.files.thumbDir + "look-" + look.entry.key + ".png")
      } else if (look.kind === "text" && out.text.length <= 196640) {
        try {
          var text = JSON.parse(out.text).text
          if (typeof text === "string" && text.length <= 32768) {
            look.excerpt = text
            // Keep the reading position when more lines were appended,
            // never when another file or a rewrite replaces this passage.
            if (look.bookmark && text.startsWith(look.bookmark.text))
              Util.clampContentY(page, look.bookmark.y)
          }
        } catch (e) {}
      }
      look.bookmark = null
    }
  }
}
