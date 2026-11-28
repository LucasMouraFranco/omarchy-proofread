import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

import "../lib/Diff.js" as Diff
import "../lib/Settings.js" as Settings

// Everything Proofread shows: the header naming the model, the text with the
// fix marked in it, the buttons, the settings, and the key legend. App.qml
// owns the steps and the window; this reads its state and calls back into it.
//
// The root is the panel's key catcher: give it focus when the window opens.
PanelKeyCatcher {
  id: root

  property var app: null
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family
  property real maxBodyHeight: Style.space(400)

  readonly property color dim: Util.alpha(foreground, 0.6)
  readonly property string stage: app ? app.stage : ""
  readonly property bool settingsOpen: !!app && app.settingsOpen
  readonly property var config: app ? app.config : Settings.defaults()
  readonly property string agentName: Settings.summary(config, app && app.models ? (app.models[config.agent] || []) : [])
  readonly property int changes: stage === "result" && app ? Diff.changeCount(app.parts) : 0
  // On a result, show the marked-up changes or just the fixed text.
  property bool showClean: false

  readonly property color removedColor: app ? app.removedColor : urgent
  readonly property color addedColor: app ? app.addedColor : "#8fbf7f"

  readonly property string glyphApp: String.fromCodePoint(0xF04C6)      // spellcheck
  readonly property string glyphSettings: String.fromCodePoint(0xF0493) // cog
  readonly property string glyphCheck: String.fromCodePoint(0xF012C)    // check
  readonly property string glyphWarn: String.fromCodePoint(0xF0026)     // alert
  readonly property string glyphBack: String.fromCodePoint(Commons.I18n.rightToLeft ? 0xF0054 : 0xF004D) // arrow back

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("../i18n") }

  implicitHeight: column.implicitHeight

  blocked: form.capturingKeys
  onStageChanged: if (stage !== "result") showClean = false

  onReturnRequested: {
    if (settingsOpen) closeSettings()
    else if (stage === "result") app.replace()
    else if (stage === "error") app.startFix()
    else if (stage === "empty" || stage === "unchanged") app.dismiss()
  }
  onCloseRequested: settingsOpen ? closeSettings() : app.dismiss()
  onTabRequested: function(direction) { settingsOpen ? closeSettings() : openSettings() }
  onTextKey: function(text) {
    if (settingsOpen) return
    if (text === "r" && (stage === "result" || stage === "unchanged" || stage === "error")) app.startFix()
    else if (text === "s") openSettings()
    else if (text === "d" && stage === "result") showClean = !showClean
  }

  // What the legend shows: the keys that do something right now.
  readonly property var legend: {
    if (settingsOpen) return [
      { keys: ["Esc"], label: strings.t("keys.back") }
    ]
    if (stage === "result") return [
      { keys: ["↵"], label: strings.t("keys.replace") },
      { keys: ["d"], label: showClean ? strings.t("keys.changes") : strings.t("keys.result") },
      { keys: ["r"], label: strings.t("keys.retry") },
      { keys: ["s"], label: strings.t("keys.settings") }
    ]
    if (stage === "error") return [
      { keys: ["↵"], label: strings.t("keys.retry") },
      { keys: ["s"], label: strings.t("keys.settings") }
    ]
    return [
      { keys: ["s"], label: strings.t("keys.settings") },
      { keys: ["Esc"], label: strings.t("keys.close") }
    ]
  }

  function seconds(ms) {
    return Commons.I18n.formatNumber(ms / 1000, 1) + "s"
  }

  // ------------------------------------------------------------ settings

  // Settings save as they change; going back asks again when they changed
  // what does the fixing.
  property string configAtOpen: ""

  function openSettings() {
    configAtOpen = Settings.serialize(config)
    app.settingsOpen = true
  }

  function closeSettings() {
    app.settingsOpen = false
    Qt.callLater(function() { root.forceActiveFocus() })
    var changed = Settings.serialize(config) !== configAtOpen
    if (changed && app.original !== "" && stage !== "empty") app.startFix()
  }

  // ------------------------------------------------------------ layout

  Column {
    id: column
    width: parent.width
    spacing: Style.space(14)

    // Header: icon, name, what is happening, and who is doing it.
    Item {
      width: parent.width
      height: Math.max(iconTile.height, titleBlock.implicitHeight, agentButton.implicitHeight)

      Rectangle {
        id: iconTile
        width: Style.space(40)
        height: width
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        radius: Math.max(4, Style.cornerRadius * 0.8)
        color: Util.alpha(root.stage === "error" && !root.settingsOpen ? root.urgent : root.accent, 0.16)

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.settingsOpen ? root.glyphSettings
            : root.stage === "error" ? root.glyphWarn
            : root.stage === "unchanged" ? root.glyphCheck
            : root.glyphApp
          color: root.stage === "error" && !root.settingsOpen ? root.urgent : root.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.display
        }
      }

      Column {
        id: titleBlock
        anchors.left: iconTile.right
        anchors.leftMargin: Style.space(12)
        anchors.right: agentButton.visible ? agentButton.left : parent.right
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.settingsOpen ? strings.t("title.settings") : "Proofread"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.heading
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: {
            if (!root.app) return ""
            if (root.settingsOpen) return strings.t("status.settings")
            if (root.stage === "working") return strings.t("status.working").arg(root.seconds(root.app.elapsedMs))
            if (root.stage === "result") return strings.tn("status.changes", root.changes)
              .arg(Commons.I18n.formatNumber(root.changes)).arg(root.seconds(root.app.elapsedMs))
            if (root.stage === "unchanged") return strings.t("status.noChanges").arg(root.seconds(root.app.elapsedMs))
            if (root.stage === "empty") return strings.t("status.empty")
            if (root.stage === "error") return strings.t("status.error")
            return ""
          }
          color: root.stage === "error" && !root.settingsOpen ? root.urgent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }
      }

      Button {
        id: agentButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.settingsOpen
        text: root.agentName
        iconText: root.glyphSettings
        tooltipText: strings.t("action.settings")
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.bodySmall
        bordered: true
        onClicked: root.openSettings()
      }
    }

    // ---------------------------------------------------------- the text

    ButtonGroup {
      visible: !root.settingsOpen && root.stage === "result"
      options: [
        { value: "changes", label: strings.t("view.changes") },
        { value: "result", label: strings.t("view.result") }
      ]
      value: root.showClean ? "result" : "changes"
      focusable: false
      fontFamily: root.fontFamily
      fontSize: Style.font.bodySmall
      foreground: root.foreground
      background: Commons.Color.popups.background
      onChanged: function(value) { root.showClean = value === "result" }
    }

    Rectangle {
      id: textBox
      visible: !root.settingsOpen && root.stage !== "empty"
      width: parent.width
      height: Math.min(bodyText.implicitHeight + Style.space(28), root.maxBodyHeight)
      radius: Math.max(4, Style.cornerRadius * 0.8)
      color: Util.alpha(root.foreground, 0.045)
      border.width: 1
      border.color: Util.alpha(root.stage === "error" ? root.urgent : root.foreground, root.stage === "error" ? 0.4 : 0.1)
      clip: true

      Flickable {
        id: bodyFlick
        anchors.fill: parent
        anchors.margins: Style.space(14)
        contentWidth: width
        contentHeight: bodyText.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: bodyFlick.contentHeight > bodyFlick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Text {
          id: bodyText
          width: bodyFlick.width
          wrapMode: Text.Wrap
          color: root.stage === "working" ? Util.alpha(root.foreground, 0.45)
            : root.stage === "error" ? root.urgent
            : root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          lineHeight: 1.25
          // The diff is rich text built from escaped parts (Diff.toHtml);
          // everything else is plain.
          textFormat: root.stage === "result" && !root.showClean ? Text.RichText : Text.PlainText
          text: {
            if (!root.app) return ""
            if (root.stage === "result") {
              if (root.showClean) return root.app.fixed
              return Diff.toHtml(root.app.parts, {
                removed: root.removedColor,
                added: root.addedColor,
                addedBackground: Util.alpha(root.addedColor, 0.18)
              })
            }
            if (root.stage === "error") return root.app.errorText
            return root.app.original
          }
        }
      }

      // While the agent works: a light sweeping along the bottom edge.
      Rectangle {
        visible: root.stage === "working"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.max(2, Style.space(2))
        color: Util.alpha(root.accent, 0.15)
        clip: true

        Rectangle {
          id: sweep
          width: parent.width * 0.3
          height: parent.height
          radius: height / 2
          color: root.accent
          // Constant motion, so linear; parked when animations are off.
          NumberAnimation on x {
            running: root.stage === "working" && Style.duration(1200) > 0
            from: -sweep.width
            to: textBox.width
            duration: 1200
            loops: Animation.Infinite
          }
        }
      }
    }

    Text {
      visible: !root.settingsOpen && (root.stage === "empty" || root.stage === "error")
      width: parent.width
      textFormat: Text.PlainText
      text: root.stage === "empty" ? strings.t("empty.body") : strings.t("error.retryHint")
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      wrapMode: Text.Wrap
    }

    SettingsForm {
      id: form
      visible: root.settingsOpen
      width: parent.width
      app: root.app
      strings: strings
      foreground: root.foreground
      urgent: root.urgent
      fontFamily: root.fontFamily
      onKeyboardReleased: root.forceActiveFocus()
    }

    // ---------------------------------------------------------- footer

    Rectangle {
      width: parent.width
      height: 1
      color: Util.alpha(root.foreground, 0.08)
    }

    Item {
      width: parent.width
      height: Math.max(buttons.implicitHeight, legendFlow.implicitHeight)

      KeyLegend {
        id: legendFlow
        anchors.left: parent.left
        anchors.right: buttons.left
        anchors.rightMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        items: root.legend
        foreground: root.foreground
        fontFamily: root.fontFamily
      }

      Row {
        id: buttons
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)

        Button {
          visible: root.settingsOpen
          text: strings.t("action.back")
          iconText: root.glyphBack
          foreground: root.foreground
          fontFamily: root.fontFamily
          bordered: true
          selected: true
          onClicked: root.closeSettings()
        }

        Button {
          visible: !root.settingsOpen && (root.stage === "result" || root.stage === "unchanged" || root.stage === "error")
          text: strings.t("action.retry")
          foreground: root.foreground
          fontFamily: root.fontFamily
          bordered: true
          onClicked: root.app.startFix()
        }

        Button {
          visible: !root.settingsOpen
          text: root.stage === "result" || root.stage === "working" ? strings.t("action.cancel") : strings.t("action.close")
          foreground: root.foreground
          fontFamily: root.fontFamily
          bordered: true
          onClicked: root.app.dismiss()
        }

        Button {
          visible: !root.settingsOpen && root.stage === "result"
          text: strings.t("action.replace")
          iconText: root.glyphCheck
          foreground: root.foreground
          fontFamily: root.fontFamily
          bordered: true
          selected: true
          onClicked: root.app.replace()
        }
      }
    }
  }
}
