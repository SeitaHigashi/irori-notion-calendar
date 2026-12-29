import QtQuick

// Under the settings rows: whether the last sync worked, and a button to sync again.
Item {
  id: root
  required property var api
  readonly property var s: api.state
  readonly property var theme: api.theme
  readonly property bool failed: !!s && s.status !== "" && s.status !== "ok"
  width: parent ? parent.width : 0
  implicitHeight: 50

  Column {
    anchors { left: parent.left; right: button.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
    spacing: 2
    Text {
      width: parent.width
      wrapMode: Text.Wrap
      text: !root.s || !root.s.dbId ? "Not connected" : root.failed ? root.s.status : root.s.status === "ok" ? "Connected" : "Connecting…"
      color: root.failed ? root.theme.danger : root.theme.fg
      font.family: root.theme.font
      font.pixelSize: root.theme.textLg
      font.weight: Font.Medium
    }
    Text {
      visible: !!root.s && root.s.syncedAt > 0
      text: visible ? root.s.calendarEvents.length + " events. Last sync " + Qt.formatTime(new Date(root.s.syncedAt), "HH:mm") : ""
      color: root.theme.fgDim
      font.family: root.theme.font
      font.pixelSize: root.theme.textSm
    }
  }
  Rectangle {
    id: button
    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
    width: label.implicitWidth + 24
    height: 30
    radius: root.theme.radiusSm ?? 8
    color: root.theme.ink(area.containsMouse && !root.api.feedback ? 0.1 : 0.06)
    Text { id: label; anchors.centerIn: parent; text: "Sync now"; color: root.theme.fg; font.family: root.theme.font; font.pixelSize: root.theme.textMd }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.s?.sync()
      Component.onCompleted: if (root.api.feedback) root.api.feedback(area) }
  }
}
