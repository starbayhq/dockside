import { test } from "node:test"
import assert from "node:assert/strict"
import { missing, shell } from "./shell.mjs"

const body = `property var seen: []
  Services.Worker {
    id: worker
    stdout: StdioCollector { id: said }
    onDone: function(ok) { root.seen = root.seen.concat([[ok, said.text.trim()]]) }
  }`

test("a worker delivers the last request only, and a failed start does not stop the next", { skip: missing }, async t => {
  const s = await shell(t, body)
  // Replaced while it runs, although it still prints its answer.
  await s.run(`worker.submit(["bash", "-c", "trap 'echo late; exit 0' TERM; sleep 5 & wait"], "a", true)`)
  await s.run(`worker.submit(["echo", "two"], "b")`)
  await s.until("root.seen", [[true, "two"]])
  // The same source: the one running finishes, then the newest runs.
  await s.run(`root.seen = [], worker.submit(["bash", "-c", "sleep .2; echo one"], "c", true), worker.submit(["echo", "skipped"], "c"), worker.submit(["echo", "last"], "c")`)
  await s.until("root.seen", [[true, "one"], [true, "last"]])
  await s.run(`root.seen = [], worker.submit(["/no/such/program"], "d")`)
  await s.until("root.seen.length", 1)
  assert.equal((await s.run("root.seen"))[0][0], false)
  await s.until("worker.command.length", 0)
  await s.run(`worker.submit(["false"], "e")`)
  await s.until("root.seen.length", 2)
  await s.run(`worker.submit(["echo", "well"], "f")`)
  await s.until("root.seen[2]", [true, "well"])
  await s.until("worker.command.length", 0)
  // Nothing to do cancels what runs.
  await s.run(`root.seen = [], worker.submit(["bash", "-c", "sleep .1; echo no"], "g", true), worker.submit(null)`)
  await new Promise(done => setTimeout(done, 300))
  assert.deepEqual(await s.run("root.seen"), [])
  await s.until("worker.command.length", 0)
})
