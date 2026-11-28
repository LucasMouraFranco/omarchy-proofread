import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

import "lib/Diff.js" as Diff
import "lib/Settings.js" as Settings
import "components"

// Proofread as an app: select text anywhere, open it with a keybind or from
// Super+Space ("Proofread"), or with
//
//   omarchy-shell shell summon lucasmourafranco.proofread '{}'
//
// It copies the selection, asks the chosen agent for a fix, shows what
// changed, and pastes the fix over the selection on Enter. bin/proofread does
// the copying, the asking and the pasting; this is the window around it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string pluginId: (manifest && manifest.id) || "lucasmourafranco.proofread"
  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string bin: pluginDir + "/bin/proofread"
  readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
  readonly property string configDir: configHome + "/proofread"
  readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/proofread"

  property bool opened: false

  // capturing (window not shown yet), working, result, unchanged, empty,
  // error. Settings is a view over any of them.
  property string stage: ""
  property bool settingsOpen: false
  property string original: ""
  property string fixed: ""
  property var parts: []
  property string errorText: ""
  // Set by Enter: close, then paste, instead of forgetting the text.
  property bool pasting: false
  // How long the agent has been at it, and how long the last fix took.
  property double startedAt: 0
  property int elapsedMs: 0

  Timer {
    interval: 100
    repeat: true
    running: root.opened && root.stage === "working"
    onTriggered: root.elapsedMs = Date.now() - root.startedAt
  }

  // ------------------------------------------------------------ settings

  property var config: Settings.defaults()
  property bool configBroken: false

  FileView {
    id: configFile
    path: root.configDir + "/config.json"
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: {
      var parsed = Settings.parse(text())
      root.configBroken = !parsed.ok
      root.config = parsed.config
    }
    onLoadFailed: function(error) {
      // Missing until settings are first changed.
      root.configBroken = false
      root.config = Settings.defaults()
    }
  }

  function saveConfig(next) {
    if (configBroken) return
    config = Settings.normalize(next)
    pendingConfig = Settings.serialize(next)
    mkdirProc.running = true
  }

  property string pendingConfig: ""

  Process {
    id: mkdirProc
    command: ["mkdir", "-p", root.configDir]
    onExited: if (root.pendingConfig !== "") configFile.setText(root.pendingConfig)
  }

  // ------------------------------------------------------------ models

  // What each agent offers, from ~/.cache/proofread (instant) and refreshed
  // by `proofread models` whenever the settings open.
  property var models: ({ claude: Settings.FALLBACK_MODELS.claude, codex: Settings.FALLBACK_MODELS.codex })
  property var modelsLoading: ({})
  property var modelsError: ({})

  function setModels(agent, text) {
    var list = Settings.parseModels(text)
    if (!list) return false
    var next = Object.assign({}, models)
    next[agent] = list
    models = next
    return true
  }

  function setFlag(name, agent, value) {
    var next = Object.assign({}, root[name])
    next[agent] = value
    root[name] = next
  }

  FileView {
    path: root.cacheDir + "/models-claude.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.setModels("claude", text())
  }

  FileView {
    path: root.cacheDir + "/models-codex.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.setModels("codex", text())
  }

  function refreshModels(agent) {
    if (agent !== "claude" && agent !== "codex") return
    var proc = agent === "claude" ? claudeModelsProc : codexModelsProc
    if (proc.running) return
    setFlag("modelsLoading", agent, true)
    setFlag("modelsError", agent, "")
    proc.running = true
  }

  Process {
    id: claudeModelsProc
    command: [root.bin, "models", "claude"]
    stdout: StdioCollector { id: claudeModelsOut }
    stderr: StdioCollector { id: claudeModelsErr }
    onExited: function(code) {
      root.setFlag("modelsLoading", "claude", false)
      // The cache file changed too; reading stdout here just saves a beat.
      Qt.callLater(function() {
        if (code !== 0 || !root.setModels("claude", claudeModelsOut.text))
          root.setFlag("modelsError", "claude", root.lastLine(claudeModelsErr.text) || "Could not list the models.")
      })
    }
  }

  Process {
    id: codexModelsProc
    command: [root.bin, "models", "codex"]
    stdout: StdioCollector { id: codexModelsOut }
    stderr: StdioCollector { id: codexModelsErr }
    onExited: function(code) {
      root.setFlag("modelsLoading", "codex", false)
      Qt.callLater(function() {
        if (code !== 0 || !root.setModels("codex", codexModelsOut.text))
          root.setFlag("modelsError", "codex", root.lastLine(codexModelsErr.text) || "Could not list the models.")
      })
    }
  }

  // ------------------------------------------------------------ theme

  // The shell has no green, so the diff takes green and red from the current
  // Omarchy theme, and follows it when the theme changes.
  property color addedColor: "#8fbf7f"
  property color removedColor: Commons.Color.urgent

  FileView {
    path: (Quickshell.env("HOME") || "") + "/.local/state/omarchy/current/theme/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var green = root.themeColor(text(), "green")
      var red = root.themeColor(text(), "red")
      if (green) root.addedColor = green
      if (red) root.removedColor = red
    }
  }

  function themeColor(toml, key) {
    var match = new RegExp("^" + key + "\\s*=\\s*\"(#[0-9a-fA-F]{6})\"", "m").exec(String(toml))
    return match ? match[1] : ""
  }

  // ------------------------------------------------------------ the steps

  function open(payloadJson) {
    // A second summon while busy (the key pressed twice) changes nothing.
    if (stage === "capturing" || opened) return
    stage = "capturing"
    settingsOpen = false
    original = ""
    fixed = ""
    parts = []
    errorText = ""
    pasting = false
    captureProc.running = true
  }

  function close() {
    opened = false
    settingsOpen = false
    fixProc.running = false
    // Detached: the shell unloads this panel once it hides, which would kill
    // a child process (and the paste waits for the panel to be gone).
    if (pasting) Quickshell.execDetached([bin, "paste"])
    else if (stage !== "") Quickshell.execDetached([bin, "cancel"])
    stage = ""
  }

  function dismiss() {
    if (shell && typeof shell.hide === "function") shell.hide(pluginId)
    else close()
  }

  function startFix() {
    if (original === "") return
    stage = "working"
    errorText = ""
    startedAt = Date.now()
    elapsedMs = 0
    fixProc.running = false
    fixProc.command = [bin, "fix"].concat(Settings.fixArgs(config))
    fixProc.running = true
  }

  function replace() {
    if (stage !== "result") return
    pasting = true
    dismiss()
  }

  function lastLine(text) {
    var lines = String(text || "").split("\n").filter(function(l) { return l.trim() !== "" })
    return lines.length > 0 ? lines[lines.length - 1].trim() : ""
  }

  // Exit and end of output arrive in either order; each step reports once
  // it has both.
  Process {
    id: captureProc
    command: [root.bin, "capture"]
    property var exitCode: null
    property bool outDone: false
    onStarted: { exitCode = null; outDone = false }
    stdout: StdioCollector { id: captureOut; onStreamFinished: { captureProc.outDone = true; captureProc.report() } }
    onExited: function(code) { exitCode = code; report() }
    function report() {
      if (exitCode === null || !outDone) return
      root.original = exitCode === 0 ? captureOut.text : ""
      exitCode = null
      root.opened = true
      if (root.original === "") root.stage = "empty"
      else root.startFix()
    }
  }

  Process {
    id: fixProc
    property var exitCode: null
    property bool outDone: false
    property bool errDone: false
    onStarted: { exitCode = null; outDone = false; errDone = false }
    stdout: StdioCollector { id: fixOut; onStreamFinished: { fixProc.outDone = true; fixProc.report() } }
    stderr: StdioCollector { id: fixErr; onStreamFinished: { fixProc.errDone = true; fixProc.report() } }
    onExited: function(code) { exitCode = code; report() }
    function report() {
      if (exitCode === null || !outDone || !errDone) return
      var code = exitCode
      exitCode = null
      if (root.stage !== "working") return
      root.elapsedMs = Date.now() - root.startedAt
      if (code !== 0) {
        root.errorText = root.lastLine(fixErr.text) || "The agent failed."
        root.stage = "error"
        return
      }
      root.fixed = fixOut.text
      root.parts = Diff.diff(root.original, root.fixed)
      root.stage = Diff.changeCount(root.parts) > 0 ? "result" : "unchanged"
    }
  }

  // ------------------------------------------------------------ the window

  OverlayWindow {
    shown: root.opened
    WlrLayershell.namespace: "proofread"

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.35)

      MouseArea {
        anchors.fill: parent
        onClicked: root.dismiss()
      }
    }

    Item {
      id: card
      readonly property int pad: Style.spacing.popupPadding
      width: Math.min(Style.space(620), parent.width - Style.space(32))
      height: Math.min(view.implicitHeight + pad * 2, parent.height - Style.space(64))
      anchors.centerIn: parent

      // Swallow clicks so only the scrim outside the card closes it.
      MouseArea { anchors.fill: parent; onClicked: {} }

      BorderSurface {
        anchors.fill: parent
        // Solid, even when the theme makes popups translucent: those rely on a
        // compositor blur this window does not get, and text over an
        // unblurred desktop is hard to read.
        readonly property color base: Commons.Color.popups.background
        color: Qt.rgba(base.r, base.g, base.b, 1)
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
        radius: Style.cornerRadius
      }

      ProofreadView {
        id: view
        anchors.fill: parent
        anchors.margins: card.pad
        focus: true
        app: root
        foreground: Commons.Color.popups.text
        fontFamily: Style.font.family
        maxBodyHeight: Math.max(Style.space(120), (card.parent ? card.parent.height : 800) * 0.6)
      }
    }
  }

  onOpenedChanged: if (opened) Qt.callLater(function() { if (root.opened) view.forceActiveFocus() })
}
