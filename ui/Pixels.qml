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
  readonly property var pending: new Map()
  property real pixelScale: 1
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
      // Only a full-size, square image can use the transparent rim check.
      const side = image.sourceSize.width
      pending.set(url, { side: pixelScale >= 2 && side <= 256 && image.sourceSize.height === side
        && image.implicitWidth === side && image.implicitHeight === side ? side : 0 })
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
    // The first dock can change while a display is being unplugged.
    if (sampling && sampling !== wallpaper?.url) {
      unloadImage(sampling)
      sampling = ""
    }
    if (!available || !wallpaper) return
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
    pending.forEach(function(request, url) {
      if (pixels.isImageLoading(url)) return
      const data = pixels.read(url)
      const fit = request.fit || (data ? Art.iconOptics(data.data, data.width, data.height) : null)
      const side = request.side
      if (fit && fit.overflows && side) {
        if (!request.fit) {
          request.fit = fit
          pixels.loadImage(url, Qt.size(side, side))
          if (!pixels.isImageLoading(url)) Qt.callLater(pixels.flush)
          return
        }
        if (data && data.width === side && data.height === side && Art.clearIconRim(data.data, side, fit))
          fit.clearSize = side
      }
      pixels.pending.delete(url)
      if (pixels.fits.size >= 256) pixels.fits.delete(pixels.fits.keys().next().value)
      pixels.fits.set(url, fit)
      changed = true
    })
    if (changed) revision++
  }
}
