import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

import "../lib/Settings.js" as Settings

// Who fixes the text: the agent, its model, how hard it thinks, and how fast
// it answers. Each choice offers only what the chosen model supports, and
// saves as soon as it changes.
Column {
  id: root

  property var app: null
  property var strings: null
  property color foreground: Commons.Color.foreground
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family

  readonly property color dim: Util.alpha(foreground, 0.6)
  readonly property var config: app ? app.config : Settings.defaults()
  readonly property string agent: config.agent
  readonly property bool builtIn: agent === "claude" || agent === "codex"
  readonly property var agentCfg: builtIn ? config[agent] : null
  readonly property var models: app && builtIn ? (app.models[agent] || []) : []
  readonly property var model: agentCfg ? Settings.findModel(models, agentCfg.model) : null
  readonly property bool loading: !!app && builtIn && !!app.modelsLoading[agent]
  readonly property string loadError: app && builtIn ? (app.modelsError[agent] || "") : ""
  readonly property int labelWidth: Style.space(84)

  // Fields and open pickers own the keyboard while they have it.
  readonly property bool capturingKeys: commandField.activeFocus || modelPicker.popupOpen || effortPicker.popupOpen

  spacing: Style.space(12)

  // A field let go of the keyboard (Enter or Esc): the view takes it back.
  signal keyboardReleased()

  function t(key) { return strings ? strings.t(key) : key }

  function save(changes) {
    var next = Settings.copy(config)
    for (var k in changes) next[k] = changes[k]
    app.saveConfig(next)
  }

  function saveAgent(changes) {
    var next = Settings.copy(config)
    for (var k in changes) next[agent][k] = changes[k]
    // A model change drops a thinking level or speed it does not offer.
    next[agent] = Settings.fitToModel(next[agent], Settings.findModel(models, next[agent].model))
    app.saveConfig(next)
  }

  // The model list can't go stale while you look at it.
  onAgentChanged: if (app && visible) app.refreshModels(agent)
  onVisibleChanged: if (app && visible) app.refreshModels(agent)

  // One labelled row of the form.
  component FormRow: Item {
    id: row
    property string label: ""
    default property alias content: slot.data
    width: root.width
    height: Math.max(rowLabel.implicitHeight, slot.childrenRect.height)

    Text {
      id: rowLabel
      width: root.labelWidth
      anchors.top: parent.top
      anchors.topMargin: Math.max(0, (Style.spacing.controlHeight - implicitHeight) / 2)
      textFormat: Text.PlainText
      text: row.label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Item {
      id: slot
      anchors.left: rowLabel.right
      anchors.leftMargin: Style.space(12)
      anchors.right: parent.right
      height: childrenRect.height
    }
  }

  Text {
    visible: !!root.app && root.app.configBroken
    width: parent.width
    textFormat: Text.PlainText
    text: root.t("settings.broken")
    color: root.urgent
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.Wrap
  }

  FormRow {
    label: root.t("settings.agent")

    ButtonGroup {
      options: Settings.AGENTS
      value: root.agent
      fontFamily: root.fontFamily
      fontSize: Style.font.bodySmall
      foreground: root.foreground
      background: Commons.Color.popups.background
      onChanged: function(value) { root.save({ agent: value }) }
    }
  }

  FormRow {
    visible: root.builtIn
    label: root.t("settings.model")

    Column {
      width: parent.width
      spacing: Style.space(4)

      Row {
        width: parent.width
        spacing: Style.space(6)

        SearchableDropdown {
          id: modelPicker
          width: parent.width - refreshButton.width - parent.spacing
          showLabel: false
          // Codex can run on whatever its own config picks.
          options: root.agent === "codex"
            ? [{ value: "", label: root.t("settings.codexDefault"), description: root.t("settings.codexDefaultHint") }].concat(root.models)
            : root.models
          value: root.agentCfg ? root.agentCfg.model : ""
          triggerLabel: root.model ? root.model.label : (root.agentCfg && root.agentCfg.model ? root.agentCfg.model : root.t("settings.codexDefault"))
          fontFamily: root.fontFamily
          onChanged: function(value) { root.saveAgent({ model: value }) }
        }

        PanelActionButton {
          id: refreshButton
          anchors.verticalCenter: modelPicker.verticalCenter
          iconText: String.fromCodePoint(0xF0450) // refresh
          tooltipText: root.t("settings.refresh")
          foreground: root.foreground
          fontFamily: root.fontFamily
          enabled: !root.loading
          bordered: true
          onClicked: root.app.refreshModels(root.agent)

          RotationAnimation on rotation {
            running: root.loading && Style.duration(1000) > 0
            from: 0; to: 360
            duration: 1000
            loops: Animation.Infinite
            onRunningChanged: if (!running) refreshButton.rotation = 0
          }
        }
      }

      Text {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        text: root.loadError !== "" ? root.loadError
          : root.loading ? root.t("settings.loadingModels")
          : root.model ? root.model.description : ""
        color: root.loadError !== "" ? root.urgent : root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }
  }

  FormRow {
    // Only when there are levels to pick from.
    visible: root.builtIn && (!root.model || root.model.efforts.length > 0 || root.model.thinkingOff)
    label: root.t("settings.thinking")

    Dropdown {
      id: effortPicker
      width: Math.min(parent.width, Style.space(220))
      showLabel: false
      options: Settings.effortOptions(root.model, root.t("settings.thinkingDefault"), root.t("settings.thinkingOff"))
      value: root.agentCfg ? root.agentCfg.effort : ""
      fontFamily: root.fontFamily
      onChanged: function(value) { root.saveAgent({ effort: value }) }
    }
  }

  FormRow {
    visible: root.builtIn && !!root.model && root.model.speeds.length > 0
    label: root.t("settings.speed")

    Column {
      width: parent.width
      spacing: Style.space(4)

      ButtonGroup {
        id: speedGroup
        options: Settings.speedOptions(root.model, root.agent === "codex" ? root.t("settings.speedCodexDefault") : root.t("settings.speedStandard"))
        value: root.agentCfg ? root.agentCfg.speed : ""
        fontFamily: root.fontFamily
        fontSize: Style.font.bodySmall
        foreground: root.foreground
        background: Commons.Color.popups.background
        onChanged: function(value) { root.saveAgent({ speed: value }) }
      }

      Text {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        text: {
          if (!root.model || !root.agentCfg || root.agentCfg.speed === "") return ""
          var s = root.model.speeds.filter(function(x) { return x.value === root.agentCfg.speed })[0]
          return s ? s.description : ""
        }
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }
  }

  FormRow {
    visible: root.agent === "custom"
    label: root.t("settings.command")

    Column {
      width: parent.width
      spacing: Style.space(4)

      TextField {
        id: commandField
        width: parent.width
        placeholderText: root.t("settings.commandPlaceholder")
        text: root.config.command
        font.family: root.fontFamily
        onEditingFinished: if (text.trim() !== root.config.command) root.save({ command: text.trim() })
        Keys.onEscapePressed: root.keyboardReleased()
        Keys.onReturnPressed: root.keyboardReleased()
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: root.t("settings.commandHint")
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }
  }
}
