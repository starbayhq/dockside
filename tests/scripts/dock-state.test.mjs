// scripts/dock-state.sh: what Omarchy's own dock is doing.
import { test } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"

const script = fileURLToPath(new URL("../../scripts/dock-state.sh", import.meta.url))

function ask(t, { visibility = "always", background = "auto", loaded = true, omarchy = true } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "dockside-state-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  if (omarchy) writeFileSync(join(dir, "omarchy"), `#!/bin/bash
case "$*" in
  "dock visibility") echo "${visibility}" ;;
  "dock background") echo "${background}" ;;
  "plugin list --json") echo '[{"id":"starbay.dockside"}]' ;;
  *) exit 1 ;;
esac
`, { mode: 0o700 })
  writeFileSync(join(dir, "omarchy-shell"), `#!/bin/bash\nexit ${loaded ? 0 : 1}\n`, { mode: 0o700 })
  return spawnSync("/bin/bash", [script], { env: { HOME: dir, PATH: dir }, encoding: "utf8", timeout: 5000 })
}

test("it reports visibility, background, whether the dock is loaded, and the plugins", t => {
  assert.equal(ask(t).stdout, 'always\nauto\ntrue\n[{"id":"starbay.dockside"}]\n')
  assert.equal(ask(t, { visibility: "off", background: "none", loaded: false }).stdout.split("\n")[2], "false")
})

test("an unknown answer, or no Omarchy, is a failure and not a guess", t => {
  for (const broken of [{ visibility: "" }, { visibility: "sometimes" }, { background: "pink" }, { omarchy: false }]) {
    const result = ask(t, broken)
    assert.notEqual(result.status, 0)
    assert.equal(result.stdout, "")
  }
})
