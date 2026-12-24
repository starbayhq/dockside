// Plays each story in stories/ on a real Hyprland with the dock, all in a
// sandbox. KEEP=<folder> keeps their pictures and logs.
import { describe, test } from "node:test"
import assert from "node:assert/strict"
import { execFile } from "node:child_process"
import { existsSync, mkdtempSync, readdirSync, rmSync } from "node:fs"
import { cpus, tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"

const here = fileURLToPath(new URL("./", import.meta.url))
const lacking = ["bwrap", "sway", "Hyprland", "quickshell", "foot", "wtype", "grim", "python3"].filter(p => !existsSync("/usr/bin/" + p))
if (!existsSync("/usr/share/omarchy/shell")) lacking.push("Omarchy")

describe("on a desktop", { skip: lacking.length > 0 && "requires " + lacking.join(", "), concurrency: Math.min(5, Math.ceil(cpus().length / 3)) }, () => {
  for (const file of readdirSync(join(here, "stories"))) {
    const story = file.replace(".py", "")
    test(story, async t => {
      const out = process.env.KEEP ? join(process.env.KEEP, story) : mkdtempSync(join(tmpdir(), "dockside-desktop-"))
      if (!process.env.KEEP) t.after(() => rmSync(out, { recursive: true, force: true }))
      const { code, said } = await new Promise(done => execFile(join(here, "run.sh"), ["stories/" + story, out], { timeout: 90000 },
        (error, stdout, stderr) => done({ code: error ? error.code ?? 1 : 0, said: stdout + stderr })))
      if (code === 77) return t.skip(said.trim())
      assert.equal(code, 0, said)
    })
  }
})
