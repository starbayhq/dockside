import { test } from "node:test"
import assert from "node:assert/strict"
import { missing, shell } from "./shell.mjs"

test("launch feedback follows new windows, independent timeouts and cancellation", { skip: missing }, async t => {
  const s = await shell(t, `Services.Apps { id: apps }`)
  const pending = "apps.launches.map(l => l.key)"
  await s.run('apps.windows = [{key:"one", toplevel:1}], apps.trackLaunch("one"), apps.trackLaunch("two"), apps.trackLaunch("one")')
  // Refocusing the same window does nothing. A replacement with the same
  // app id settles the launch even if the total window count didn't change.
  await s.run('apps.windows = [{key:"one", toplevel:1, focused:true}]')
  assert.deepEqual(await s.run(pending), ["two", "one"])
  await s.run('apps.windows = [{key:"one", toplevel:2}]')
  assert.deepEqual(await s.run(pending), ["two"])
  // Bring the first deadline forward without making the test wait ten seconds.
  await s.run('apps.trackLaunch("three"), apps.launches[0].until = Date.now(), apps.launches = apps.launches.slice()')
  await s.until(pending, ["three"])
  await s.run('apps.interrupted = true, apps.trackLaunch("four")')
  assert.deepEqual(await s.run(pending), [])
})
