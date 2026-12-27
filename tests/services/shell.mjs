// Runs parts of the dock in a Quickshell of their own: no window, its own home
// folder, and nothing of the desktop it is started from. A test looks inside
// with `run`, and waits for something with `until`.
import assert from "node:assert/strict"
import { execFile, spawn } from "node:child_process"
import { existsSync, mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import { setTimeout as delay } from "node:timers/promises"
import { fileURLToPath } from "node:url"
import { promisify } from "node:util"

const root = fileURLToPath(new URL("../../", import.meta.url))
const omarchy = "/usr/share/omarchy/shell/"
export const missing = !existsSync("/usr/bin/quickshell") ? "requires Quickshell" : !existsSync(omarchy + "Commons") && "requires Omarchy"

// `body` is what goes in the shell, with the dock's folders at hand as "Dock/…".
export async function shell(t, body, prepare = () => {}, env = {}) {
  const home = mkdtempSync(join(tmpdir(), "dockside-shell-"))
  const put = (path, text) => {
    mkdirSync(dirname(join(home, path)), { recursive: true })
    writeFileSync(join(home, path), text)
    return join(home, path)
  }
  for (const name of ["Commons", "Ui"]) symlinkSync(omarchy + name, join(home, name))
  symlinkSync(root, join(home, "Dock"))
  put("shell.qml", `import QtQuick
import Quickshell
import Quickshell.Io
import "Dock/services" as Services
import "Dock/ui" as Ui
import "Dock/ui/folders" as Folders
ShellRoot {
  id: root
  // Edits in the linked checkout must not restart this fixture mid-test.
  settings.watchFiles: false
  IpcHandler {
    target: "test"
    function run(code: string): string { return JSON.stringify(eval(code)) ?? "null" }
  }
  ${body}
}
`)
  prepare({ home, put })
  const child = spawn("/usr/bin/quickshell", ["--no-color", "-p", home], {
    env: { PATH: home + ":/usr/bin", LANG: "C.UTF-8", HOME: home, XDG_RUNTIME_DIR: home, QT_QPA_PLATFORM: "offscreen", QT_QUICK_BACKEND: "software",
      QS_NO_CRASH_HANDLER: "1", DBUS_SESSION_BUS_ADDRESS: "unix:path=" + join(home, "no-bus"), ...env }
  })
  let log = ""
  for (const out of [child.stdout, child.stderr]) out.on("data", text => log += text)
  t.after(async () => {
    child.kill()
    await new Promise(done => child.exitCode !== null || child.signalCode ? done() : child.on("exit", done))
    rmSync(home, { recursive: true, force: true })
  })

  async function run(code) {
    // In brackets: the command line would take apart an argument like [a, b].
    const { stdout } = await promisify(execFile)("/usr/bin/quickshell", ["--no-color", "ipc", "--any-display", "-p", home, "call", "test", "run", `(${code})`],
      { env: { PATH: "/usr/bin", HOME: home, XDG_RUNTIME_DIR: home, QT_QPA_PLATFORM: "offscreen" }, timeout: 5000 })
    return JSON.parse(stdout.trimEnd().split("\n").at(-1)) // After Quickshell's own remarks.
  }
  // The value of `code` once it equals `wanted`.
  async function until(code, wanted = true, ms = 6000) {
    const end = Date.now() + ms
    let last
    while (Date.now() < end) {
      last = await run(code).catch(e => String(e.stderr || e))
      try { assert.deepEqual(last, wanted); return last } catch {}
      await delay(25)
    }
    assert.deepEqual(last, wanted, code + "\n" + log)
  }
  await until("1", 1, 10000)
  return { home, put, run, until, pid: child.pid, log: () => log }
}
