.pragma library

// Folders on the dock: their settings, what a listing may hold, and the kind
// of each file.

function validFolderPath(path) {
  return typeof path === "string" && path.length <= 4096 &&
    /^(\/|~(\/|$))/.test(path) && !/[\x00-\x1f\x7f]|\/\.\.(?:\/|$)/.test(path)
}

function folderList(raw) {
  return Array.isArray(raw.folders) ? raw.folders : [{ path: "~/Downloads", name: "Downloads", icon: "folder-download" }]
}

// The folders the dock shows, each with a name, an icon and its options.
function folders(raw) {
  return folderList(raw).filter(visibleFolder).map(function(f) {
    // Keep the original spelling on disk. A dragged child needs a clean URI.
    // "/.." can cross a symlink, so leave such entries hidden and untouched.
    var path = f.path.replace(/\/+/g, "/").replace(/\/\.(?=\/|$)/g, "") || "/"
    return Object.assign({
      path: path,
      name: typeof f.name === "string" && f.name ? f.name : path.replace(/\/+$/, "").split("/").pop(),
      icon: typeof f.icon === "string" && /^[a-z0-9-]+$/.test(f.icon) ? f.icon : placeIcon(path)
    }, folderOptions(f))
  })
}

// Your own folders are drawn like in Files.
function placeIcon(path) {
  var place = /^(?:~|\/home\/[^\/]+)\/(Download|Documents|Pictures|Music|Videos)s?\/?$/.exec(path)
  return place ? "folder-" + place[1].toLowerCase() : "folder"
}

function visibleFolder(f) {
  return f && validFolderPath(f.path)
}

// "~/Music/" and "/home/sam/Music" are one folder.
function hasFolder(path, folders, home) {
  function full(p) { return p.replace(/^~(?=\/|$)/, function() { return home }).replace(/\/+$/, "") }
  return folders.some(function(f) { return full(f.path) === full(path) })
}

// The one new local folder in a drop, "" when there is none.
function newFolder(paths, folders, home) {
  if (!paths || paths.length !== 1 || !validFolderPath(paths[0]) || !paths[0].startsWith("/")) return ""
  var path = paths[0].replace(/\/+$/, "")
  return !path || hasFolder(path, folders, home) ? "" : path
}

// Edit the original entry. Hidden entries and keys from other versions survive.
function editFolder(raw, index, patch) {
  var list = folderList(raw).slice()
  for (var i = 0; i < list.length; i++) {
    if (!visibleFolder(list[i]) || index-- !== 0) continue
    if (patch) {
      // Copy "__proto__" as ordinary JSON data, then return a plain record.
      var edited = Object.assign(Object.create(null), list[i], patch)
      list[i] = Object.setPrototypeOf(edited, Object.prototype)
    } else list.splice(i, 1)
    return list
  }
  return null
}

// The first of each is the default.
var FOLDER_SORTS = ["added", "modified", "created", "name", "kind"]
var FOLDER_VIEWS = ["auto", "fan", "grid", "list"]
var FOLDER_DISPLAYS = ["folder", "stack"]

// The fan shows at most this many; "auto" fans a folder that fits.
var FAN_MAX = 10

// The most entries a folder popup shows; the rest are in the file manager.
var SHOWN_MAX = 120

// A folder's sort, view and display, each its default when unset or unknown.
function folderOptions(f) {
  f = f && typeof f === "object" ? f : {}
  return {
    sort: FOLDER_SORTS.indexOf(f.sort) >= 0 ? f.sort : FOLDER_SORTS[0],
    view: FOLDER_VIEWS.indexOf(f.view) >= 0 ? f.view : FOLDER_VIEWS[0],
    display: FOLDER_DISPLAYS.indexOf(f.display) >= 0 ? f.display : FOLDER_DISPLAYS[0]
  }
}

// No shell expansion. The worker's shorter soft deadline normally returns a
// partial scan. timeout also covers a blocked filesystem or decoder.
function listCommand(script, dir, sort, limit) {
  if (!dir || !limit) return null
  return ["timeout", "-k", "0.3", "2", "python3", "-BIS", script, dir,
    FOLDER_SORTS.indexOf(sort) >= 0 ? sort : "added", String(limit === 3 ? 3 : SHOWN_MAX)]
}

// Only reconstructed child paths reach open, drag or preview. A malformed,
// killed or missing worker must never masquerade as an empty folder.
function parseListing(text, dir, limit) {
  var failed = { count: 0, failed: true, partial: false, items: [], there: "", node: "" }
  if (!text || text.length > 131072) return failed
  var data
  try { data = JSON.parse(text) } catch (e) { return failed }
  if (data && typeof data.there === "string" && /^(?:\/|$)/.test(data.there) && /^(?:\d+-\d+)?$/.test(data.node)) {
    // Without this folder, the nearest one above it, and which one it is.
    failed.there = data.there
    failed.node = data.node
  }
  if (!data || data.failed !== false || typeof data.partial !== "boolean" ||
      !Number.isInteger(data.count) || data.count < 0 || data.count > 20000 ||
      !Array.isArray(data.items) || data.items.length > Math.min(data.count, limit) ||
      (!data.partial && data.items.length !== Math.min(data.count, limit))) return failed
  var base = String(dir).replace(/\/+$/, "")
  for (var i = 0; i < data.items.length; ++i) {
    var item = data.items[i]
    if (!item || typeof item.name !== "string" || !item.name || item.name.length > 255 ||
        item.name[0] === "." || /[\/\0]/.test(item.name) || typeof item.dir !== "boolean" ||
        !Number.isInteger(item.size) || item.size < 0 ||
        (item.key !== undefined && (item.dir || typeof item.key !== "string" || !/^[a-f0-9]{32}$/.test(item.key))) ||
        (item.thumb !== undefined && (!item.key || typeof item.thumb !== "string" ||
          item.thumb !== "local" && !/^(?:normal|large|x-large|xx-large)\/[a-f0-9]{32}\.png$/.test(item.thumb)))) return failed
    item.path = base + "/" + item.name
    var dot = item.name.lastIndexOf(".")
    item.ext = !item.dir && dot > 0 ? item.name.slice(dot + 1).toLowerCase() : ""
  }
  data.there = failed.there
  data.node = failed.node
  return data
}

// Thumbnail availability can change between scans of the same files.
function sameFolderEntry(a, b) {
  return a === b || !!a && !!b && a.path === b.path && a.dir === b.dir && a.size === b.size && a.key === b.key
}

function sameFolderRows(before, after) {
  return before.length === after.length && before.every(function(e, i) { return sameFolderEntry(e, after[i]) })
}

function previewCommand(script, folder, args, look) {
  if (!args.length) return null
  return ["timeout", "-k", "0.3", look ? "3" : "13", "python3", "-BIS", script,
    look ? "look" : "thumbs", folder].concat(args)
}

// Keep the real name untouched for file operations and URI encoding.
function fileLabel(name) {
  var s = String(name)
  return /[\r\n\t\u2028\u2029]/.test(s)
    ? s.replace(/\r\n|[\n\r\u2028\u2029]/g, "↵").replace(/\t/g, "⇥")
    : s
}

function fileUrl(path) {
  return "file://" + String(path).split("/").map(encodeURIComponent).join("/")
}

// Inside a subfolder a fan has no room for the way back: it shows as a grid.
function folderView(view, count, nested) {
  if (nested && view !== "list") return "grid"
  if (view !== "auto") return view
  return count <= FAN_MAX ? "fan" : "grid"
}

function makeMap(groups) {
  var map = Object.create(null)
  for (var k in groups) {
    var list = groups[k]
    for (var i = 0; i < list.length; i++) map[list[i]] = k
  }
  return map
}

var THUMB_KINDS = makeMap({
  image: ["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp", "heic", "heif", "avif", "jxl", "tif", "tiff", "raw", "cr2", "nef", "arw", "dng", "raf", "pdf"],
  video: ["mp4", "mkv", "webm", "mov", "avi"]
})

var FILE_KINDS = makeMap({
  image: ["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp", "heic", "heif", "avif", "jxl", "tif", "tiff", "raw", "cr2", "nef", "arw", "dng", "raf"],
  video: ["mp4", "mkv", "webm", "mov", "avi"],
  audio: ["mp3", "flac", "ogg", "opus", "wav", "m4a"],
  pdf: ["pdf"],
  text: ["txt", "md", "log", "rrdata"],
  document: ["epub", "doc", "docx", "odt", "rtf"],
  code: ["sh", "bash", "zsh", "fish", "py", "js", "mjs", "ts", "rb", "pl", "lua", "qml", "html", "htm", "json", "css", "toml", "yaml", "yml"],
  font: ["ttf", "otf", "woff", "woff2"],
  archive: ["zip", "tar", "gz", "xz", "zst", "7z", "rar", "bz2"],
  package: ["deb", "rpm", "pkg"],
  executable: ["appimage", "exe", "msi", "bin"],
  disc: ["iso", "img", "dmg"],
  database: ["db", "sqlite", "sqlite3"],
  spreadsheet: ["xls", "xlsx", "ods", "csv"],
  presentation: ["ppt", "pptx", "odp"]
})

var KIND_COLORS = {
  pdf: "red", text: "blue", document: "blue", code: "cyan", image: "cyan", disc: "cyan", database: "cyan",
  audio: "magenta", font: "magenta", video: "orange", presentation: "orange",
  archive: "yellow", package: "yellow", spreadsheet: "green", executable: "green"
}

// Keep originals out of Qt's decoders. The worker rechecks type, identity
// and size before opening an input, including after a rename or a symlink swap.
function thumbKind(entry) {
  if (entry.dir || entry.thumb) return ""
  var kind = THUMB_KINDS[entry.ext] || ""
  return entry.size > (kind === "video" ? 512 : 32) * 1024 * 1024 ? "" : kind
}

var LOOK_KINDS = makeMap({
  image: ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "tif", "tiff", "ico"],
  text: ["txt", "md", "json", "js", "mjs", "ts", "qml", "py", "sh", "bash", "zsh", "fish", "conf", "cfg", "ini",
    "toml", "yaml", "yml", "xml", "html", "css", "csv", "log", "lua", "c", "h", "cpp", "hpp", "rs", "go", "java",
    "kt", "rb", "php", "sql", "diff", "patch", "desktop", "service", "env", "srt", "tex"]
})

function lookKind(entry) {
  if (!entry || !entry.key || entry.dir) return ""
  var kind = LOOK_KINDS[entry.ext] || ""
  return entry.size > (kind === "text" ? 8 : 32) * 1024 * 1024 ? "" : kind
}

// An entry's kind, in the words of Omarchy's Files.
function fileKind(entry) {
  if (entry.dir) return "folder"
  return FILE_KINDS[entry.ext] || "file"
}

// The theme color (colors.toml) each kind is drawn in, as in Files.
function kindColorName(kind) {
  return KIND_COLORS[kind] || "muted"
}

// A mixed selection is all or nothing for every drop target. Keep the
// authority separate, reject ambiguous separators and decode exactly once.
function droppedPaths(urls) {
  // Keep the entire batch within argv limits for the copy, trash and send helpers.
  if (!urls || urls.length > 1024) return []
  var bytes = 0
  var paths = []
  for (var i = 0; i < urls.length; i++) {
    var match = /^file:\/\/(?:localhost)?(\/[^?#]*)$/i.exec(String(urls[i]))
    if (!match || /%2f|\/\/|[\x00-\x1f\x7f]/i.test(match[1])) return []
    var path
    try {
      path = decodeURIComponent(match[1])
      // Each escape here represents one UTF-8 byte.
      var length = encodeURIComponent(path).replace(/%../g, "_").length
      bytes += length + 1
      if (length >= 4096 || bytes > 128 * 1024) return []
    } catch (e) { return [] }
    if (/^\/+$/.test(path) || /\0|\/\.\.?(?:\/|$)/.test(path)) return []
    paths.push(path)
  }
  return paths
}
