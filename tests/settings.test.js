// node --test tests/
const test = require("node:test")
const assert = require("node:assert")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const source = fs.readFileSync(path.join(__dirname, "../lib/Settings.js"), "utf8")
const S = vm.createContext({})
vm.runInContext(source.replace(/^\.pragma library$/m, ""), S)

const plain = (v) => JSON.parse(JSON.stringify(v))

const HAIKU = { value: "haiku", label: "Haiku 5.5", description: "", efforts: ["low", "medium", "high"], defaultEffort: "", thinkingOff: false, speeds: [] }
const OPUS = { value: "opus", label: "Opus 5.5", description: "", efforts: ["low", "high", "max"], defaultEffort: "", thinkingOff: false, speeds: [{ value: "fast", label: "Fast", description: "" }] }
const SONNET46 = { value: "claude-sonnet-4-6", label: "Sonnet 4.6", description: "", efforts: ["low"], defaultEffort: "", thinkingOff: true, speeds: [] }

test("a missing or empty file means the defaults", () => {
  assert.deepStrictEqual(plain(S.parse("")), { ok: true, config: plain(S.defaults()) })
})

test("a broken file is reported, not silently replaced", () => {
  assert.strictEqual(S.parse("{ not json").ok, false)
})

test("version 1 settings keep their models", () => {
  const cfg = S.normalize({ agent: "codex", models: { claude: "sonnet", codex: "gpt-x" } })
  assert.strictEqual(cfg.agent, "codex")
  assert.strictEqual(cfg.claude.model, "sonnet")
  assert.strictEqual(cfg.codex.model, "gpt-x")
})

test("junk never reaches the command line", () => {
  const cfg = S.normalize({ agent: "rm -rf", claude: { model: 42, effort: "low; rm -rf ~", speed: "$(x)" }, command: ["x"] })
  assert.deepStrictEqual(plain(cfg.claude), { model: "haiku", effort: "", speed: "" })
  assert.strictEqual(cfg.agent, "claude")
  assert.strictEqual(cfg.command, "")
})

test("a custom command stays on one line", () => {
  assert.strictEqual(S.normalize({ agent: "custom", command: "opencode run\necho hidden" }).command, "opencode run echo hidden")
})

test("the thinking choices are the ones the model takes", () => {
  assert.deepStrictEqual(plain(S.effortOptions(SONNET46, "Default", "Off").map((o) => o.value)), ["", "off", "low"])
  assert.deepStrictEqual(plain(S.effortOptions(HAIKU, "Default", "Off").map((o) => o.label)), ["Default", "Low", "Medium", "High"])
  assert.deepStrictEqual(plain(S.speedOptions(OPUS, "Standard").map((o) => o.value)), ["", "fast"])
})

test("switching models drops what the new one can't do", () => {
  assert.deepStrictEqual(plain(S.fitToModel({ model: "haiku", effort: "max", speed: "fast" }, HAIKU)), { model: "haiku", effort: "", speed: "" })
  assert.deepStrictEqual(plain(S.fitToModel({ model: "opus", effort: "max", speed: "fast" }, OPUS)), { model: "opus", effort: "max", speed: "fast" })
  assert.deepStrictEqual(plain(S.fitToModel({ model: "haiku", effort: "off", speed: "" }, HAIKU)), { model: "haiku", effort: "", speed: "" })
  // Without the list yet, keep everything.
  assert.deepStrictEqual(plain(S.fitToModel({ model: "x", effort: "max", speed: "fast" }, null)), { model: "x", effort: "max", speed: "fast" })
})

test("the fix gets the chosen agent's settings", () => {
  const cfg = S.normalize({ agent: "codex", codex: { model: "gpt-6.2-sol", effort: "low", speed: "ultrafast" } })
  assert.deepStrictEqual(plain(S.fixArgs(cfg)), ["codex", "gpt-6.2-sol", "low", "ultrafast", ""])
  assert.deepStrictEqual(plain(S.fixArgs(S.normalize({ agent: "custom", command: "gemini -p" }))), ["custom", "", "", "", "gemini -p"])
})

test("the header names model, thinking and speed", () => {
  const cfg = S.normalize({ claude: { model: "opus", effort: "low", speed: "fast" } })
  assert.strictEqual(S.summary(cfg, [OPUS]), "Opus 5.5 · Low · Fast")
  assert.strictEqual(S.summary(cfg, []), "opus · Low · Fast")
  assert.strictEqual(S.summary(S.normalize({ agent: "codex", codex: { effort: "" } }), []), "Codex default")
  assert.strictEqual(S.summary(S.normalize({ agent: "custom", command: "/usr/bin/ollama run llama3" })), "ollama")
})

test("model lists are checked before use", () => {
  assert.strictEqual(S.parseModels("nope"), null)
  assert.strictEqual(S.parseModels("[]"), null)
  const list = S.parseModels(JSON.stringify([{ value: "m", efforts: ["low", "bad value"], speeds: [{ value: "x y" }, { value: "fast", label: "Fast" }] }]))
  assert.deepStrictEqual(plain(list[0].efforts), ["low"])
  assert.deepStrictEqual(plain(list[0].speeds.map((s) => s.value)), ["fast"])
})

test("settings survive a round trip", () => {
  const cfg = { agent: "codex", claude: { model: "opus", effort: "max", speed: "fast" }, codex: { model: "gpt-x", effort: "low", speed: "priority" }, command: "gemini -p" }
  assert.deepStrictEqual(plain(S.parse(S.serialize(cfg)).config), cfg)
})
