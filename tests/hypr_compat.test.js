// Unit tests for quickshell/hypr/HyprCompat.js: Hyprland < 0.57 (Hyprlang) vs >= 0.57 (Lua).
// Run with: node --test tests/
const { test } = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const src = fs.readFileSync(path.join(__dirname, "..", "quickshell", "hypr", "HyprCompat.js"), "utf8")
  .replace(/^\.pragma library\s*$/m, "")
const ctx = {}
vm.runInNewContext(
  src + ";this.api = { parseVersion, setVersionFromOutput, dispatchFocusWorkspace, dispatchFocusWindow, dispatchCloseWindow, dispatchMoveWindow, dispatchSetFloating, dispatchSetOpacity, blurCommand };",
  ctx
)
const api = ctx.api

test("parseVersion parses Hyprland JSON and plain-text outputs across versions", () => {
  const v57 = api.parseVersion('{"branch":"main","tag":"v0.57.2","version":"0.57.2"}')
  assert.equal(v57.major, 0)
  assert.equal(v57.minor, 57)
  assert.equal(v57.patch, 2)
  assert.equal(v57.useLua, true)

  const v53 = api.parseVersion('{"tag":"v0.53.3"}')
  assert.equal(v53.minor, 53)
  assert.equal(v53.useLua, false)

  const v48 = api.parseVersion("Hyprland 0.48.1 built from branch main")
  assert.equal(v48.minor, 48)
  assert.equal(v48.useLua, false)

  const v100 = api.parseVersion('{"version":"1.0.0"}')
  assert.equal(v100.useLua, true)

  assert.equal(api.parseVersion(""), null)
  assert.equal(api.parseVersion("not a version"), null)
})

test("dispatchers format Lua syntax for >= 0.57 and Hyprlang syntax for < 0.57", () => {
  assert.equal(api.dispatchFocusWorkspace(3, true), "hl.dsp.focus({ workspace = 3 })")
  assert.equal(api.dispatchFocusWorkspace(3, false), "workspace 3")

  assert.equal(api.dispatchFocusWindow("0xabc", true), 'hl.dsp.focus({ window = "address:0xabc" })')
  assert.equal(api.dispatchFocusWindow("0xabc", false), "focuswindow address:0xabc")

  assert.equal(api.dispatchCloseWindow("0xabc", true), 'hl.dsp.window.close({ window = "address:0xabc" })')
  assert.equal(api.dispatchCloseWindow("0xabc", false), "closewindow address:0xabc")

  assert.equal(api.dispatchMoveWindow("0xabc", 4, true), 'hl.dsp.window.move({ workspace = 4, window = "address:0xabc", follow = false })')
  assert.equal(api.dispatchMoveWindow("0xabc", 4, false), "movetoworkspacesilent 4,address:0xabc")

  assert.equal(api.dispatchSetFloating("0xabc", true, true), 'hl.dsp.window.float({ action = "set", window = "address:0xabc" })')
  assert.equal(api.dispatchSetFloating("0xabc", true, false), "setfloating address:0xabc")
  assert.equal(api.dispatchSetFloating("0xabc", false, false), "settiled address:0xabc")

  assert.equal(api.dispatchSetOpacity("0xabc", 0.52, true), 'hl.dsp.window.set_prop({ prop = "opacity", value = 0.52, window = "address:0xabc" })')
  assert.equal(api.dispatchSetOpacity("0xabc", 0.52, false), "setprop address:0xabc opacity 0.52")
})

test("blurCommand uses eval for 0.57+, modern layerrule for 0.53-0.56, and legacy layerrule for <0.53", () => {
  const blurLayers = [{ name: "levish-blur-bar", ns: "^levish-bar$" }]
  const noBlurLayers = [{ name: "levish-blur-workspaces", ns: "^levish-workspaces$" }]

  const cmd57 = api.blurCommand(true, blurLayers, noBlurLayers, { major: 0, minor: 57, useLua: true })
  assert.equal(cmd57[0], "hyprctl")
  assert.equal(cmd57[1], "eval")
  assert.ok(cmd57[2].includes("hl.layer_rule"))

  const cmd54 = api.blurCommand(true, blurLayers, noBlurLayers, { major: 0, minor: 54, useLua: false })
  assert.equal(cmd54[0], "hyprctl")
  assert.equal(cmd54[1], "--batch")
  assert.ok(cmd54[2].includes("keyword layerrule blur on, match:namespace ^levish-bar$"))
  assert.ok(cmd54[2].includes("keyword layerrule blur off, match:namespace ^levish-workspaces$"))

  const cmd48 = api.blurCommand(true, blurLayers, noBlurLayers, { major: 0, minor: 48, useLua: false })
  assert.equal(cmd48[0], "hyprctl")
  assert.equal(cmd48[1], "--batch")
  assert.ok(cmd48[2].includes("keyword layerrule blur,^levish-bar$"))
  assert.ok(cmd48[2].includes("keyword layerrule unset,^levish-workspaces$"))
})
