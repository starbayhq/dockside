"""Read the dock's T3 Code threads, projects and icons on demand."""

import _stat
import posix
import sys
import time

_ENV_CHARS = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-:")
_URI_SAFE = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")


def _env(name):
    os_mod = sys.modules.get("os")
    if os_mod is not None:
        return os_mod.environ.get(name, "")
    val = posix.environ.get(name.encode())
    return val.decode("utf-8", "surrogateescape") if val else ""


def _uri_quote_path(path):
    if _URI_SAFE.issuperset(path):
        return path
    return "".join(c if c in _URI_SAFE else "".join(f"%{b:02X}" for b in c.encode("utf-8", "surrogateescape")) for c in path)


def _t3_env_id(userdata):
    path = userdata.rstrip("/") + "/environment-id"
    try:
        fd = posix.open(path, posix.O_RDONLY | posix.O_NONBLOCK | getattr(posix, "O_NOFOLLOW", 0))
        try:
            if not _stat.S_ISREG(posix.fstat(fd).st_mode):
                return None
            raw = posix.read(fd, 129)
        finally:
            posix.close(fd)
    except OSError:
        return None
    if len(raw) > 128:
        return None
    try:
        env = raw.decode("ascii").strip()
    except UnicodeDecodeError:
        return None
    if not (1 <= len(env) <= 128) or not env[0].isalnum() or not _ENV_CHARS.issuperset(env):
        return None
    return env


_T3_COLORS = frozenset((
    "gray", "red", "orange", "amber", "yellow", "lime", "green", "emerald", "teal",
    "cyan", "sky", "blue", "indigo", "violet", "purple", "fuchsia", "pink", "rose",
))
_FAVICON_CANDIDATES = ("favicon.png", "public/favicon.png", "web/public/favicon.png",
                       "app/icon.png", "src/app/icon.png", "assets/icon.png", "assets/logo.png")
_FAVICON_CAP = 64 * 1024


def _parse_project_icon(raw):
    if not isinstance(raw, str) or not raw or len(raw) > 256:
        return None
    import json
    try:
        data = json.loads(raw)
    except ValueError:
        return None
    if not isinstance(data, dict):
        return None
    kind = data.get("kind")
    if kind == "emoji":
        emoji = data.get("emoji")
        if isinstance(emoji, str):
            emoji = emoji.strip()
            if 1 <= len(emoji) <= 16 and all(ord(c) >= 32 for c in emoji):
                return {"kind": "emoji", "emoji": emoji}
        return None
    color = data.get("color")
    color = color if isinstance(color, str) and color in _T3_COLORS else None
    if kind == "monogram":
        text = data.get("text")
        if isinstance(text, str):
            text = text.strip()
            if 1 <= len(text) <= 8 and all(ord(c) >= 32 for c in text):
                out = {"kind": "monogram", "text": text}
                if color:
                    out["color"] = color
                return out
        return None
    if kind == "lucide":
        legacy = data.get("monogramText") or data.get("monogram")
        out = {"kind": "monogram"}
        if isinstance(legacy, str):
            legacy = legacy.strip()
            if 1 <= len(legacy) <= 8 and all(ord(c) >= 32 for c in legacy):
                out["text"] = legacy
        if color:
            out["color"] = color
        return out if len(out) > 1 else None
    return None


def _project_png(data):
    """Pass only small, single-frame PNGs without arbitrary metadata to Qt."""
    import binascii
    import struct
    import zlib
    if not data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR") or len(data) < 33:
        return None
    width, height, depth, color, compression, filtering, interlace = struct.unpack(">IIBBBBB", data[16:29])
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(color)
    if (not channels or not 1 <= width <= 256 or not 1 <= height <= 256
            or depth not in (1, 2, 4, 8, 16) or compression or filtering or interlace):
        return None
    pixels = bytearray()
    clean = bytearray(data[:8])
    i = 8
    for _ in range(256):
        length = int.from_bytes(data[i:i+4], "big")
        kind = data[i+4:i+8]
        end = i + length + 12
        if end > len(data) or zlib.crc32(data[i+4:end-4]) != int.from_bytes(data[end-4:end], "big"):
            return None
        if kind == b"IDAT":
            pixels.extend(data[i+8:end-4])
        elif kind == b"IHDR" and i != 8:
            return None
        elif kind == b"IEND":
            if length or not pixels:
                return None
            expected = (1 + (width * channels * depth + 7) // 8) * height
            inflater = zlib.decompressobj()
            try:
                if len(inflater.decompress(pixels, expected + 1)) != expected or not inflater.eof:
                    return None
            except zlib.error:
                return None
            clean.extend(data[i:end])
            return {"kind": "png", "data": binascii.b2a_base64(clean, newline=False).decode("ascii")}
        if kind in (b"IHDR", b"PLTE", b"tRNS", b"IDAT"):
            clean.extend(data[i:end])
        i = end
    return None


def _resolve_favicon(workspace_root, favicon_path):
    if not isinstance(workspace_root, str) or not workspace_root.startswith("/") or "\0" in workspace_root:
        return None
    base = workspace_root.rstrip("/")
    if not base:
        return None
    candidates = list(_FAVICON_CANDIDATES)
    if isinstance(favicon_path, str) and "\0" not in favicon_path and len(favicon_path) <= 1024:
        candidates.insert(0, favicon_path.removeprefix(base + "/"))
    flags = posix.O_RDONLY | posix.O_NONBLOCK | posix.O_NOFOLLOW | posix.O_NOCTTY
    try:
        root = posix.open(base, flags | posix.O_DIRECTORY)
    except OSError:
        return None
    try:
        for relative in candidates:
            parts = relative.split("/")
            if not relative.lower().endswith(".png") or any(p in ("", ".", "..") for p in parts):
                continue
            fd = root
            try:
                for i, part in enumerate(parts):
                    child = posix.open(part, flags | (posix.O_DIRECTORY if i < len(parts) - 1 else 0), dir_fd=fd)
                    if fd != root:
                        posix.close(fd)
                    fd = child
                st = posix.fstat(fd)
                if _stat.S_ISREG(st.st_mode) and st.st_nlink == 1 and 0 < st.st_size <= _FAVICON_CAP:
                    data = posix.read(fd, _FAVICON_CAP + 1)
                    if len(data) == st.st_size:
                        icon = _project_png(data)
                        if icon:
                            return icon
            except OSError:
                continue
            finally:
                if fd != root:
                    posix.close(fd)
    finally:
        posix.close(root)
    return None


def _abs_path(path):
    if path.startswith("/") and "/." not in path and "//" not in path:
        return path
    import os
    return os.path.abspath(path)


def _latest_runs(db):
    # Seek one row per visible thread, keeping status and completion together
    # even when two runs have the same ordinal. Never scan all runs per thread.
    runs = "orchestration_v2_projection_runs"
    # SQLite's grouped max takes the last row when every ordinal is NULL.
    join = (f" LEFT JOIN {runs} r ON r._rowid_=(SELECT CASE WHEN s.ordinal IS NULL THEN"
            f" (SELECT max(_rowid_) FROM {runs} WHERE thread_id=t.thread_id AND ordinal IS NULL)"
            f" ELSE s._rowid_ END FROM {runs} s"
            " WHERE s.thread_id=t.thread_id ORDER BY s.ordinal DESC,s._rowid_ LIMIT 1)")
    try:
        plan = db.execute("EXPLAIN QUERY PLAN SELECT r.status FROM orchestration_v2_projection_threads t" + join)
        steps = [row[3] for row in plan]
        # Verify the actual seek as well as the index. A different collation
        # can prevent a seek, and extra index columns can change which tied
        # run the grouped query selects.
        prefix, suffix = "SEARCH s USING COVERING INDEX ", " (thread_id=?)"
        if any(s.startswith("SEARCH r USING INTEGER PRIMARY KEY") for s in steps):
            for step in steps:
                if step.startswith(prefix) and step.endswith(suffix):
                    index = step[len(prefix):-len(suffix)]
                    keys = db.execute("SELECT name FROM pragma_index_info(?) ORDER BY seqno", (index,))
                    if [row[0] for row in keys] == ["thread_id", "ordinal"]:
                        return "", join
    except db.OperationalError:  # e.g. WITHOUT ROWID
        pass
    # Unrecognized plans and schemas keep the single grouped scan.
    return (f"latest AS (SELECT thread_id,status,completed_at,max(ordinal) FROM {runs} GROUP BY thread_id),",
            " LEFT JOIN latest r ON r.thread_id=t.thread_id")


def t3_threads(thread_id=None):
    home = _env("T3CODE_HOME")
    if not home:
        user_home = _env("HOME")
        if user_home:
            home = user_home.rstrip("/") + "/.t3"
        else:
            import os
            home = os.path.expanduser("~/.t3")
    home_abs = _abs_path(home).rstrip("/") or "/"
    userdata = home_abs + "/userdata"
    path = userdata + "/statev2.sqlite"
    try:
        posix.stat(path)
    except OSError:
        return None
    import sqlite3
    vis = (" WHERE t.deleted_at IS NULL AND t.archived_at IS NULL"
           " AND json_extract(t.payload_json,'$.lineage.parentThreadId') IS NULL")
    try:
        db = sqlite3.connect("file://" + _uri_quote_path(path) + "?mode=ro", uri=True, timeout=1)
        try:
            deadline = time.monotonic() + 1
            db.set_progress_handler(lambda: time.monotonic() >= deadline, 10000)
            db.row_factory = sqlite3.Row
            if thread_id is not None:
                q = "SELECT t.thread_id AS id FROM orchestration_v2_projection_threads t" + vis + " AND t.thread_id=json_extract(?,'$') LIMIT 1"
                rows = [dict(row) for row in db.execute(q, (thread_id,))]
                if rows:
                    env = _t3_env_id(userdata)
                    if env:
                        rows[0]["env"] = env
                return rows
            tcols = {row[1] for row in db.execute("PRAGMA table_info(orchestration_v2_projection_threads)")}
            pcols = {row[1] for row in db.execute("PRAGMA table_info(projection_projects)")}
            has_projects = "project_id" in tcols and "project_id" in pcols and "title" in pcols
            if has_projects:
                has_root = "workspace_root" in pcols
                has_icon = "project_icon_json" in pcols
                has_fav = "favicon_path" in pcols
                proj_key = ",t.project_id"
                blank = "coalesce(p.title,'')='' OR p.title='No project'" + (" OR p.workspace_root=?1" if has_root else "")
                proj_sel = (f",CASE WHEN {blank} THEN '' ELSE substr(p.title,1,64) END AS project"
                            f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(t.project_id,''),1,128) END AS projectId"
                            + (f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(p.project_icon_json,''),1,256) END AS _icon" if has_icon else "")
                            + (f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(p.favicon_path,''),1,1024) END AS _fav" if has_fav else "")
                            + (f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(p.workspace_root,''),1,1024) END AS _root" if has_root else ""))
                proj_join = " LEFT JOIN projection_projects p ON p.project_id=t.project_id" + (
                    " AND p.deleted_at IS NULL" if "deleted_at" in pcols else "")
                params = (home_abs + "/scratch",) if has_root else ()
            else:
                proj_sel = proj_join = proj_key = ""
                params = ()
            # Count every visible thread, then look up projects only for the
            # menu rows. Keep the same order after the optional join.
            order = " ORDER BY (t.pending OR coalesce(t.run,'')='waiting') DESC,t.priority DESC,t.recent DESC LIMIT 12"
            latest, join = _latest_runs(db)
            q = ("WITH " + latest +
                 "threads AS MATERIALIZED (SELECT t.thread_id AS id,substr(t.title,1,128) AS title,substr(r.status,1,32) AS run,"
                 "max(t.updated_at,coalesce(r.completed_at,'')) AS recent,substr(r.completed_at,1,64) AS completedAt,"
                 "t.thread_id IN (SELECT thread_id FROM orchestration_v2_projection_runtime_requests WHERE status='pending' AND kind<>'auth_refresh' AND thread_id IS NOT NULL) AS pending,"
                 "substr(json_extract(t.payload_json,'$.lastVisitedAt'),1,64) AS lastVisitedAt,"
                 "substr(json_extract(t.payload_json,'$.settledAt'),1,64) AS settledAt" + proj_key +
                 " FROM orchestration_v2_projection_threads t" + join + vis + "),"
                 "states AS (SELECT *,CASE WHEN pending OR run='waiting' THEN 3"
                 " WHEN run IN ('queued','preparing','starting','running') THEN 2"
                 " WHEN coalesce(settledAt,'')<>'' OR coalesce(completedAt,'')<=coalesce(lastVisitedAt,'') THEN 0"
                 " WHEN run='failed' THEN 3 WHEN run='completed' THEN 1 ELSE 0 END AS priority FROM threads),"
                 "menu AS (SELECT *,max(priority) OVER () AS strongest,sum(priority=2) OVER () AS workingCount"
                 " FROM states t" + order + ")"
                 " SELECT t.id,t.title,t.run,t.pending,t.completedAt,t.lastVisitedAt,t.settledAt" + proj_sel +
                 ",t.strongest,t.workingCount FROM menu t" + proj_join + order)
            rows = [dict(row) for row in db.execute(q, params)]
            if has_projects:
                cache = {}
                for row in rows:
                    raw_icon = row.pop("_icon", "")
                    raw_fav = row.pop("_fav", "")
                    raw_root = row.pop("_root", "")
                    pid = row.get("projectId") or ""
                    if not pid:
                        continue
                    if pid not in cache:
                        cache[pid] = _parse_project_icon(raw_icon) or _resolve_favicon(raw_root, raw_fav)
                    if cache[pid]:
                        row["projectIcon"] = cache[pid]
            return rows
        finally:
            db.close()
    except sqlite3.Error:
        return None
