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
  src + ";this.api = { STREAM_OVERRIDES, normalizeKey, friendlyName, classTokens, matchAudioStreams, matchesNotification, formatDuration, formatClock, formatMediaTime, parseQuickReminder, mediaMatchesApp };",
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
  assert.equal(api.formatMediaTime(42), "0:42")
  assert.equal(api.formatMediaTime(3665), "1:01:05")
})

test("parseQuickReminder extracts natural-language durations and return phrases", () => {
  const base = 1_700_000_000_000
  const r1 = api.parseQuickReminder("in 20 min stretch", base)
  assert.equal(r1.kind, "timed")
  assert.equal(r1.text, "stretch")
  assert.equal(r1.dueAt, base + 20 * 60000)

  const r2 = api.parseQuickReminder("review PR in 1h 30m", base)
  assert.equal(r2.kind, "timed")
  assert.equal(r2.text, "review PR")
  assert.equal(r2.dueAt, base + 90 * 60000)

  const r3 = api.parseQuickReminder("on return check tabs", base)
  assert.equal(r3.kind, "return")
  assert.equal(r3.text, "check tabs")

  assert.equal(api.parseQuickReminder("watch a netflix series", base), null)
})

test("mediaMatchesApp reconciles Brave and Electron player names cleanly", () => {
  assert.equal(api.mediaMatchesApp("brave-browser", "Brave", "Brave"), true)
  assert.equal(api.mediaMatchesApp("brave-browser", "Brave", "Chromium"), true)
  assert.equal(api.mediaMatchesApp("spotify", "Spotify", "Spotify"), true)
  assert.equal(api.mediaMatchesApp("com.microsoft.VSCode", "VS Code", "Spotify"), false)
})
