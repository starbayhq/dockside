import QtQuick
import QtQml.Models
import Qt.labs.folderlistmodel

// Says when something appears in a folder, leaves it or is renamed, using Qt's
// own watch on it. A file written in place is not noticed.
Instantiator {
  id: watch

  // "" watches nothing.
  property string path: ""
  // Which folder goes by that name: Qt would stay with the one it knew, so
  // another one gets a watch of its own.
  property string node: ""
  signal changed()

  model: path ? [path + "/" + node] : []
  delegate: FolderListModel {
    property bool ready: false
    property bool seen: false
    Component.onCompleted: ready = true
    // Qt takes the path out of this address and reads it as an address again,
    // so what means something in one is encoded twice. But not at first: with
    // an address that leads nowhere it starts on the working directory.
    folder: "file://" + watch.path.split("/").map(function(n) {
      return encodeURIComponent(ready ? n.replace(/[%#?]/g, encodeURIComponent) : n)
    }).join("/")
    // Only the news counts, not the names.
    nameFilters: ["\u0001"]
    showDirs: false
    onStatusChanged: {
      if (status !== FolderListModel.Ready) return
      if (seen) watch.changed()
      seen = true
    }
  }
}
