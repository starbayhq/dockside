// scripts/agents.py, tested in Python: its fixtures stand in for /proc, herdr
// and T3 Code's database.
import { test } from "node:test"
import { execFileSync } from "node:child_process"

test("the agent scanner reads only bounded, relevant data", () => {
  execFileSync("python3", ["-B", "-S", "tests/scripts/agents_test.py"], { cwd: new URL("../..", import.meta.url), timeout: 10000, stdio: "pipe" })
})
