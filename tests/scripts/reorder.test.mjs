import { test } from "node:test"
import { execFileSync } from "node:child_process"
import { mkdirSync, mkdtempSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"

test("a workspace moves with its layout, or everything goes back", t => {
  const state = mkdtempSync(join(tmpdir(), "dockside-reorder-"))
  t.after(() => rmSync(state, { recursive: true, force: true }))
  mkdirSync(join(state, "omarchy/workspace-layouts"), { recursive: true })
  execFileSync("lua", ["tests/scripts/reorder.lua"], {
    cwd: new URL("../..", import.meta.url), env: { PATH: process.env.PATH, HOME: state, XDG_STATE_HOME: state }, timeout: 10000, stdio: "pipe"
  })
})
