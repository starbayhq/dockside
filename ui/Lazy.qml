import QtQuick

// Loads a file only once it is wanted, and lets go of it after. Until then Qt
// doesn't even read it, which it would for a Loader's sourceComponent.
Loader {
  id: lazy

  property bool wanted: false
  property url file
  // What the file's root item starts with. Qt.binding keeps a value up to date.
  property var values: ({})
  // Clean up after it at once, for something as big as the settings.
  property bool big: false

  property bool ready: false
  function update() {
    if (!ready) return
    if (wanted) { if (!source.toString()) setSource(file, values) }
    else if (source.toString()) {
      setSource("")
      if (big) Qt.callLater(gc)
    }
  }
  onWantedChanged: update()
  Component.onCompleted: { ready = true; update() }
}
