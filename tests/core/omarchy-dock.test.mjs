import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const OmarchyDock = core("OmarchyDock")

test("which mode Omarchy's dock is in", () => {
  const list = enabled => `[{"id":"omarchy.dock","enabled":${enabled},"active":false}]`
  assert.equal(OmarchyDock.pluginEnabled(list(false), "omarchy.dock"), false)
  assert.equal(OmarchyDock.pluginEnabled(list(true), "omarchy.dock"), true)
  for (const text of ["invalid", "", "[]", "{}"]) assert.equal(OmarchyDock.pluginEnabled(text, "omarchy.dock"), null)
  const usual = { known: true, active: false, choice: "on", needsRestart: false, needsVisibility: false }
  const cases = [
    [[true, "first-app", true], { active: true }],
    [[true, "always", null], {}],
    [[true, "off", true], { choice: "off" }],
    [[false, "first-app", false], { choice: "minimize" }],
    [[false, "off", false], { choice: "minimize", needsVisibility: true }],
    [[true, "always", false], { needsRestart: true }],
    [[null, "always", false], {}],
    [[null, "", null], { known: false, choice: "" }]
  ]
  for (const [args, expected] of cases) assert.deepEqual(OmarchyDock.dockState(...args), { ...usual, ...expected })
})

test("a saved mode and background are restored, and nothing else", () => {
  const cases = [[false, "always", "off"], [true, "always", "always"], [true, "", "first-app"], [true, "off; rm -rf ~", "first-app"]]
  for (const [on, saved, mode] of cases) assert.equal(OmarchyDock.savedMode(on, saved), mode)
  assert.deepEqual(["auto", "glassy", "none", "bogus"].map(OmarchyDock.savedBackground), ["auto", "glassy", "", ""])
})

test("the steps to each mode save a way back before anything changes", () => {
  assert.deepEqual(OmarchyDock.dockPlan("minimize", {
    visibility: "off", background: "auto", pluginEnabled: true, savedMode: "always", savedBg: ""
  }), {
    steps: [
      ["omarchy", "plugin", "disable", "omarchy.dock"],
      ["omarchy", "dock", "background", "none"],
      ["omarchy", "dock", "visibility", "always"]
    ],
    prePatch: { omarchyDockBackgroundRestore: "auto" },
    postPatch: {},
    ensureActive: false
  })
  assert.deepEqual(OmarchyDock.dockPlan("minimize", {
    visibility: "always", background: "auto", pluginEnabled: true, savedMode: "", savedBg: ""
  }), {
    steps: [
      ["omarchy", "plugin", "disable", "omarchy.dock"],
      ["omarchy", "dock", "background", "none"]
    ],
    prePatch: { omarchyDockRestore: "always", omarchyDockBackgroundRestore: "auto" },
    postPatch: {},
    ensureActive: false
  })
  assert.deepEqual(OmarchyDock.dockPlan("off", {
    visibility: "always", background: "none", pluginEnabled: false, savedMode: "always", savedBg: "auto"
  }), {
    steps: [
      ["omarchy", "dock", "visibility", "off"],
      ["omarchy", "dock", "background", "auto"],
      ["omarchy", "plugin", "enable", "omarchy.dock"]
    ],
    prePatch: { omarchyDockRestore: "always" },
    postPatch: { omarchyDockBackgroundRestore: "" },
    ensureActive: false
  })
  assert.deepEqual(OmarchyDock.dockPlan("on", {
    visibility: "always", background: "none", pluginEnabled: false, savedMode: "always", savedBg: "auto"
  }), {
    steps: [["omarchy", "dock", "background", "auto"], ["omarchy", "plugin", "enable", "omarchy.dock"]],
    prePatch: {},
    postPatch: { omarchyDockBackgroundRestore: "" },
    ensureActive: true
  })
  assert.deepEqual(OmarchyDock.dockPlan("on", {
    visibility: "off", background: "glassy", pluginEnabled: true, savedMode: "always", savedBg: ""
  }), {
    steps: [["omarchy", "dock", "visibility", "always"]],
    prePatch: {},
    postPatch: {},
    ensureActive: true
  })
  assert.deepEqual(OmarchyDock.dockPlan("off", {
    visibility: "always", background: "none", pluginEnabled: true, savedMode: "", savedBg: "glassy"
  }), {
    steps: [
      ["omarchy", "dock", "visibility", "off"],
      ["omarchy", "dock", "background", "glassy"]
    ],
    prePatch: { omarchyDockRestore: "always" },
    postPatch: { omarchyDockBackgroundRestore: "" },
    ensureActive: false
  })
})

test("Omarchy's dock is hidden before the welcome card only when the settings file asks for it", () => {
  const ask = { onboardingHideDock: true }
  assert.equal(OmarchyDock.hideDockOnSetup(true, ask), true)
  assert.equal(OmarchyDock.hideDockOnSetup(false, ask), false)
  for (const saved of [{}, { onboardingHideDock: "true" }, { ...ask, onboardingSeen: true }, { ...ask, onboardingAutoHid: true }])
    assert.equal(OmarchyDock.hideDockOnSetup(true, saved), false)
})
