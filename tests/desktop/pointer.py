# A virtual pointer on the compositor (zwlr_virtual_pointer_v1), spoken by hand.
import os, socket, struct, time
class Pointer:
    def __init__(self, w=1920, h=1080):
        self.w, self.h = w, h
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(f"{os.environ['XDG_RUNTIME_DIR']}/{os.environ['WAYLAND_DISPLAY']}")
        self.send(1, 1, struct.pack("I", 2)); self.send(1, 0, struct.pack("I", 3))
        buf, name, done = b"", None, False
        while not done:
            buf += self.s.recv(65536)
            while len(buf) >= 8:
                obj, op = struct.unpack("II", buf[:8]); size = op >> 16; op &= 0xffff
                if len(buf) < size: break
                body, buf = buf[8:size], buf[size:]
                if obj == 2 and op == 0:
                    n, l = struct.unpack("II", body[:8])
                    if body[8:8 + l - 1] == b"zwlr_virtual_pointer_manager_v1": name = n
                if obj == 3: done = True
        iface = b"zwlr_virtual_pointer_manager_v1\0"
        self.send(2, 0, struct.pack("II", name, len(iface)) + iface + b"\0" * (-len(iface) % 4) + struct.pack("II", 1, 4))
        self.send(4, 0, struct.pack("II", 0, 5)); self.x = self.y = 0
    def send(self, obj, op, body): self.s.sendall(struct.pack("II", obj, (len(body) + 8) << 16 | op) + body)
    def t(self): return int(time.monotonic() * 1000) & 0xffffffff
    def frame(self): self.send(5, 4, b"")
    def jump(self, x, y):
        self.x, self.y = x, y
        self.send(5, 1, struct.pack("IIIII", self.t(), int(x), int(y), self.w, self.h)); self.frame()
    def move(self, x, y, ms=120):
        n = max(1, ms // 12); a, b = self.x, self.y
        for i in range(1, n + 1): self.jump(a + (x - a) * i / n, b + (y - b) * i / n); time.sleep(0.012)
    def button(self, down, code=0x110): self.send(5, 2, struct.pack("III", self.t(), code, int(down))); self.frame()
    def wheel(self, steps):
        # Vertical axis, positive down. Send both the distance and the notch count.
        self.send(5, 5, struct.pack("I", 0))
        self.send(5, 7, struct.pack("IIii", self.t(), 0, steps * 15 * 256, steps))
        self.frame()
    def finger(self, distance):
        # A touchpad delivers a continuous axis without a notch count.
        self.send(5, 5, struct.pack("I", 1))
        self.send(5, 3, struct.pack("IIi", self.t(), 0, round(distance * 256)))
        self.frame()
    def click(self, x=None, y=None, code=0x110):
        if x is not None: self.move(x, y)
        time.sleep(0.05); self.button(1, code); time.sleep(0.04); self.button(0, code); time.sleep(0.05)
    def rclick(self, x=None, y=None): self.click(x, y, 0x111)
    def rest(self, x, y, seconds):
        # A hand never keeps quite still, and a drag may start late.
        end = time.monotonic() + seconds
        while time.monotonic() < end: self.jump(x + 1, y); time.sleep(0.02); self.jump(x, y); time.sleep(0.02)
    def drag(self, a, b, hold=0.1, ms=400, drop=True):
        self.move(*a); time.sleep(0.1); self.button(1); time.sleep(0.05); self.move(*b, ms=ms); self.rest(*b, hold)
        if drop: self.button(0); time.sleep(0.05)
