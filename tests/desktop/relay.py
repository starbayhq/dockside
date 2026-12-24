# A client of one compositor and a window on another: Hyprland asks for version 6
# of xdg_wm_base, and Sway offers 5, which is enough. This passes everything on
# and changes that one number.
import array, os, select, socket, struct
run = os.environ["XDG_RUNTIME_DIR"]
server = socket.socket(socket.AF_UNIX); server.bind(run + "/wayland-relay"); server.listen(4)
old, new = (b"xdg_wm_base\0" + struct.pack("I", v) for v in (6, 5))
pairs = {}
while True:
    for s in select.select([server, *pairs], [], [])[0]:
        if s is server:
            c = server.accept()[0]; u = socket.socket(socket.AF_UNIX); u.connect(run + "/wayland-1")
            pairs[c] = (u, True); pairs[u] = (c, False); continue
        if s not in pairs: continue
        peer, client = pairs[s]
        try: data, fds, *_ = socket.recv_fds(s, 65536, 64)
        except OSError: data, fds = b"", []
        if not data:
            for x in (s, peer): pairs.pop(x, None); x.close()
            continue
        if client: data = data.replace(old, new)
        sent = socket.send_fds(peer, [data], fds) if fds else peer.send(data)
        if sent < len(data): peer.sendall(data[sent:])
        for fd in fds: os.close(fd)
