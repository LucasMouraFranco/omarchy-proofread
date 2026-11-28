import QtQuick
import qs.Commons
import qs.Commons as Commons

// The keys you can press right now, along the bottom of the panel: a keycap
// (or a few for a chord) and a word for each.
//
//   items: [{ keys: ["Ctrl", "↵"], label: "save" }, ...]
Flow {
  id: root

  property var items: []
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  spacing: Style.space(14)

  Repeater {
    model: root.items

    Row {
      required property var modelData
      spacing: Style.space(5)

      Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Repeater {
          model: modelData.keys

          // A keycap: a raised face on a slightly darker base, so it reads
          // as a key rather than a tag.
          Item {
            required property string modelData
            width: Math.max(height, cap.implicitWidth + Style.space(10))
            height: Math.round(Style.font.caption * 1.8)

            Rectangle {
              anchors.fill: parent
              radius: Math.max(3, Style.cornerRadius * 0.5)
              color: Util.alpha(root.foreground, 0.22)
            }

            Rectangle {
              anchors.fill: parent
              anchors.bottomMargin: Math.max(1, Style.space(2))
              radius: Math.max(3, Style.cornerRadius * 0.5)
              color: Qt.tint(Commons.Color.popups.background, Util.alpha(root.foreground, 0.1))
              border.width: 1
              border.color: Util.alpha(root.foreground, 0.22)

              Text {
                id: cap
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: modelData
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Math.max(8, Style.font.caption - 1)
              }
            }
          }
        }
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: modelData.label
        color: Util.alpha(root.foreground, 0.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
