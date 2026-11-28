.pragma library

// The agents Proofread can ask, and the settings file that picks one:
// ~/.config/proofread/config.json
//
//   {
//     "agent": "claude",
//     "claude": { "model": "haiku", "effort": "low", "speed": "" },
//     "codex": { "model": "", "effort": "low", "speed": "" },
//     "command": ""
//   }
//
// effort is "" (the model's default), a level the model lists, or "off" (no
// thinking, Claude only). speed is "" (the agent's default) or one the model
// lists: "fast" for Claude, a service tier such as "priority" or "ultrafast"
// for Codex. bin/proofread builds the command line from these.

var AGENTS = [
  { value: "claude", label: "Claude Code" },
  { value: "codex", label: "Codex" },
  { value: "custom", label: "Custom" }
]

// Shown until `proofread models` has listed the real ones.
var FALLBACK_MODELS = {
  claude: [
    { value: "haiku", label: "Haiku", description: "Fastest for quick answers", efforts: ["low", "medium", "high"], defaultEffort: "", thinkingOff: false, speeds: [] },
    { value: "sonnet", label: "Sonnet", description: "Efficient for routine tasks", efforts: ["low", "medium", "high"], defaultEffort: "", thinkingOff: false, speeds: [] },
    { value: "opus", label: "Opus", description: "Best for complex work", efforts: ["low", "medium", "high"], defaultEffort: "", thinkingOff: false, speeds: [] }
  ],
  codex: []
}

var MAX_FIELD = 500

function defaults() {
  return {
    agent: "claude",
    claude: { model: "haiku", effort: "low", speed: "" },
    codex: { model: "", effort: "low", speed: "" },
    command: ""
  }
}

function field(value, limit) {
  return typeof value === "string" ? value.trim().slice(0, limit || MAX_FIELD) : ""
}

// A level or speed id goes on the agent's command line: keep it to a word.
function word(value) {
  var v = field(value, 40)
  return /^[a-z][a-z0-9_-]*$/.test(v) ? v : ""
}

function agentConfig(raw, fallback) {
  var out = { model: fallback.model, effort: fallback.effort, speed: fallback.speed }
  if (!raw || typeof raw !== "object") return out
  if (typeof raw.model === "string") out.model = field(raw.model, 80)
  if (typeof raw.effort === "string") out.effort = word(raw.effort)
  if (typeof raw.speed === "string") out.speed = word(raw.speed)
  return out
}

function normalize(raw) {
  var cfg = defaults()
  if (!raw || typeof raw !== "object") return cfg
  for (var i = 0; i < AGENTS.length; i++) if (AGENTS[i].value === raw.agent) cfg.agent = raw.agent
  cfg.claude = agentConfig(raw.claude, cfg.claude)
  cfg.codex = agentConfig(raw.codex, cfg.codex)
  // Version 1 kept only the model, under "models".
  var old = raw.models && typeof raw.models === "object" ? raw.models : null
  if (old && !raw.claude && field(old.claude)) cfg.claude.model = field(old.claude, 80)
  if (old && !raw.codex && typeof old.codex === "string") cfg.codex.model = field(old.codex, 80)
  if (cfg.claude.model === "") cfg.claude.model = "haiku"
  // A command is one line: newlines would hide what actually runs.
  cfg.command = field(raw.command).replace(/[\r\n]+/g, " ")
  return cfg
}

// { ok, config }. A file that is not JSON is reported, not overwritten.
function parse(text) {
  if (!String(text || "").trim()) return { ok: true, config: defaults() }
  try {
    return { ok: true, config: normalize(JSON.parse(text)) }
  } catch (e) {
    return { ok: false, config: defaults() }
  }
}

function serialize(cfg) {
  return JSON.stringify(normalize(cfg), null, 2) + "\n"
}

function copy(cfg) {
  return JSON.parse(JSON.stringify(cfg))
}

function agentLabel(value) {
  for (var i = 0; i < AGENTS.length; i++) if (AGENTS[i].value === value) return AGENTS[i].label
  return value
}

// ------------------------------------------------------------ models

// The model list `proofread models` printed, checked, or null.
function parseModels(text) {
  var list
  try { list = JSON.parse(text) } catch (e) { return null }
  if (!Array.isArray(list)) return null
  var out = []
  for (var i = 0; i < list.length && out.length < 100; i++) {
    var m = list[i]
    if (!m || typeof m !== "object" || !field(m.value)) continue
    out.push({
      value: field(m.value, 80),
      label: field(m.label, 60) || field(m.value, 80),
      description: field(m.description, 120),
      efforts: (Array.isArray(m.efforts) ? m.efforts : []).map(word).filter(Boolean).slice(0, 10),
      defaultEffort: word(m.defaultEffort),
      thinkingOff: m.thinkingOff === true,
      speeds: (Array.isArray(m.speeds) ? m.speeds : []).filter(function(s) { return s && word(s.value) }).slice(0, 5).map(function(s) {
        return { value: word(s.value), label: field(s.label, 30) || word(s.value), description: field(s.description, 120) }
      })
    })
  }
  return out.length > 0 ? out : null
}

function findModel(models, value) {
  for (var i = 0; i < (models || []).length; i++) if (models[i].value === value) return models[i]
  return null
}

function capitalize(text) {
  return text ? text.charAt(0).toUpperCase() + text.slice(1) : text
}

// Thinking levels the model takes, as Dropdown options. "" is the model's
// own default.
function effortOptions(model, defaultLabel, offLabel) {
  var options = [{ value: "", label: defaultLabel }]
  if (model && model.thinkingOff) options.push({ value: "off", label: offLabel })
  var efforts = model ? model.efforts : []
  for (var i = 0; i < efforts.length; i++) options.push({ value: efforts[i], label: capitalize(efforts[i]) })
  return options
}

// Speeds the model offers, as ButtonGroup options, after the default.
function speedOptions(model, defaultLabel) {
  var options = [{ value: "", label: defaultLabel }]
  var speeds = model ? model.speeds : []
  for (var i = 0; i < speeds.length; i++) options.push({ value: speeds[i].value, label: speeds[i].label, tooltip: speeds[i].description })
  return options
}

// Picking another model drops a level or speed it does not offer. Without a
// model list yet, nothing is dropped.
function fitToModel(agentCfg, model) {
  var out = { model: agentCfg.model, effort: agentCfg.effort, speed: agentCfg.speed }
  if (!model) return out
  if (out.effort === "off" ? !model.thinkingOff : (out.effort !== "" && model.efforts.indexOf(out.effort) < 0)) out.effort = ""
  var speeds = model.speeds.map(function(s) { return s.value })
  if (out.speed !== "" && speeds.indexOf(out.speed) < 0) out.speed = ""
  return out
}

// ------------------------------------------------------------ the call

// Arguments after `proofread fix`.
function fixArgs(cfg) {
  if (cfg.agent === "custom") return ["custom", "", "", "", cfg.command]
  var a = cfg[cfg.agent]
  return [cfg.agent, a.model, a.effort, a.speed, ""]
}

// What the header says is doing the work: "Haiku 5.5 · Low · Fast".
function summary(cfg, models) {
  if (cfg.agent === "custom") {
    var first = cfg.command.split(/\s+/)[0] || ""
    return first ? first.replace(/^.*\//, "") : agentLabel("custom")
  }
  var a = cfg[cfg.agent]
  var model = findModel(models, a.model)
  var parts = [model ? model.label : (a.model || agentLabel(cfg.agent) + " default")]
  if (a.effort === "off") parts.push("No thinking")
  else if (a.effort) parts.push(capitalize(a.effort))
  if (a.speed) {
    var speed = model ? model.speeds.filter(function(s) { return s.value === a.speed })[0] : null
    parts.push(speed ? speed.label : capitalize(a.speed))
  }
  return parts.join(" · ")
}
