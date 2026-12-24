import QtQuick
import "../core/Art.js" as Art
import "../core/Colors.js" as Colors

// Reads pictures' pixels on one small hidden canvas: how each icon sits in its
// box, and the wallpaper's tone behind the dock. Fits are kept by address, so a
// new theme's icons get a fresh one.
Canvas {
  id: pixels
  visible: false
  width: 40
  height: width

  // ---- icons ------------------------------------------------------------------

  readonly property var fits: new Map()
  readonly property var pending: new Set()
  property int revision: 0

  // The fit of an Image, undefined until it is known and null if it can't be.
  function lookup(image) {
    const url = String(image.source)
    if (fits.has(url)) return fits.get(url)
    if (!available || !image.implicitWidth || !image.implicitHeight) return null
    if (!/^(file:|image:|data:image\/|qrc:)/i.test(url)) return null
    // Only bindings waiting for a fit need to run again.
    const version = revision
    if (!pending.has(url)) {
      const factor = width / Math.max(image.implicitWidth, image.implicitHeight)
      pending.add(url)
      loadImage(url, Qt.size(Math.max(1, Math.round(image.implicitWidth * factor)),
                             Math.max(1, Math.round(image.implicitHeight * factor))))
      if (!isImageLoading(url)) Qt.callLater(flush)
    }
    return undefined
  }

  // ---- the wallpaper ----------------------------------------------------------

  // { url, width, height, edge }: the picture, the screen it covers and the
  // dock's edge.
  property var wallpaper: null
  signal sampled(string url, var tone)
  property string sampling: ""
  onWallpaperChanged: sample()
  function sample() {
    if (!available || !wallpaper) return
    if (sampling && sampling !== wallpaper.url) unloadImage(sampling)
    sampling = wallpaper.url
    // Its height follows from its shape.
    loadImage(sampling, Qt.size(96, 0))
    if (!isImageLoading(sampling)) Qt.callLater(flush)
  }

  // -----------------------------------------------------------------------------

  onAvailableChanged: if (available) { sample(); Qt.callLater(flush) }
  onImageLoaded: Qt.callLater(flush)

  // The decoded picture, independent of the screen's scale.
  function read(url) {
    const data = isImageLoaded(url) ? getContext("2d").createImageData(url) : null
    unloadImage(url)
    return data && data.width <= 512 && data.height <= 512 ? data : null
  }

  function flush() {
    if (!available) return
    if (sampling && !isImageLoading(sampling)) {
      const url = sampling, data = read(url)
      sampling = ""
      sampled(url, data ? Colors.stripTone(data, wallpaper.width, wallpaper.height, wallpaper.edge) : null)
    }
    let changed = false
    pending.forEach(function(url) {
      if (pixels.isImageLoading(url)) return
      const data = pixels.read(url)
      pixels.pending.delete(url)
      if (pixels.fits.size >= 256) pixels.fits.delete(pixels.fits.keys().next().value)
      pixels.fits.set(url, data ? Art.iconOptics(data.data, data.width, data.height) : null)
      changed = true
    })
    if (changed) revision++
  }
}
