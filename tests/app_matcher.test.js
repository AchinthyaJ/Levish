const { test } = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const src = fs.readFileSync(
  path.join(__dirname, "..", "quickshell", "island", "AppMatcher.js"),
  "utf8"
).replace(/\.pragma\s+library\s*/g, "")

const ctx = {}
vm.runInNewContext(
  src + ";this.api = { STREAM_OVERRIDES, normalizeKey, friendlyName, classTokens, matchAudioStreams, matchesNotification, formatDuration, formatClock };",
  ctx
)
const api = ctx.api

function makeStream(id, props) {
  return { id, name: props.nodeName || "", nickname: "", properties: props }
}
const propFn = (node, k) => (node.properties && node.properties[k]) || ""

test("friendlyName maps common classes cleanly", () => {
  assert.equal(api.friendlyName("com.microsoft.VSCode"), "VS Code")
  assert.equal(api.friendlyName("brave-browser"), "Brave")
  assert.equal(api.friendlyName(""), "Desktop")
})

test("matchAudioStreams matches class, override, binary/name, and PID in order", () => {
  const brave = makeStream(1, { "application.icon-name": "brave-browser", "application.name": "Brave", "application.process.binary": "brave", "application.process.id": "100" })
  const discord = makeStream(2, { "application.name": "WEBRTC VoiceEngine", "application.process.binary": "Discord", "application.process.id": "200" })
  const unknownByPid = makeStream(3, { "application.name": "CustomAudio", "application.process.binary": "python3", "application.process.id": "999" })

  assert.deepEqual(Array.from(api.matchAudioStreams("brave-browser", 500, [discord, brave], propFn).map(s => s.id)), [1])
  assert.deepEqual(Array.from(api.matchAudioStreams("vesktop", 500, [brave, discord], propFn).map(s => s.id)), [])
  assert.deepEqual(Array.from(api.matchAudioStreams("discord", 500, [brave, discord], propFn).map(s => s.id)), [2])
  assert.deepEqual(Array.from(api.matchAudioStreams("my-app", 999, [brave, unknownByPid], propFn).map(s => s.id)), [3])
  assert.deepEqual(Array.from(api.matchAudioStreams("com.microsoft.VSCode", 444, [brave, discord], propFn)), [])
})

test("matchesNotification only matches focused app", () => {
  assert.equal(api.matchesNotification("brave-browser", "YouTube - Brave", "Brave", "brave-browser"), true)
  assert.equal(api.matchesNotification("com.microsoft.VSCode", "Levish", "Discord", "discord"), false)
})

test("duration and clock formatting", () => {
  assert.equal(api.formatDuration(45), "45s")
  assert.equal(api.formatDuration(125), "2m 05s")
  assert.equal(api.formatDuration(3665), "1h 01m")
  assert.equal(api.formatClock(125), "02:05")
})
