import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Shared ScanSnap panel body. The bar dropdown and the standalone window both
// host this view; scan state lives on the Panel controller (`host`).
Item {
  id: view
  property var host: null
  property var strings: null
  implicitHeight: column.implicitHeight
  implicitWidth: 520

  component Label: Text {
    textFormat: Text.PlainText
    color: host ? host.fg : Commons.Color.foreground
    font.family: host && host.bar ? host.bar.fontFamily : Style.font.family
    font.pixelSize: Style.font.body
  }

  component Section: Label {
    color: host ? host.dim : Qt.darker(Commons.Color.foreground, 1.5)
    font.pixelSize: Style.font.caption
    font.letterSpacing: 1
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(16)

    Row {
      width: parent.width
      spacing: Style.space(14)

      Label {
        id: glyph
        text: "󰚫"
        font.pixelSize: Style.font.display
        color: host && host.busy ? host.accent : (host ? host.fg : Commons.Color.foreground)
        anchors.verticalCenter: parent.verticalCenter
        SequentialAnimation on opacity {
          running: host && host.busy && !Style.reduceMotion
          loops: Animation.Infinite
          NumberAnimation { to: 0.4; duration: Style.duration(700); easing.type: Easing.InOutSine }
          NumberAnimation { to: 1; duration: Style.duration(700); easing.type: Easing.InOutSine }
        }
        onVisibleChanged: opacity = 1
      }

      Column {
        width: parent.width - glyph.width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)
        Label {
          width: parent.width
          text: host && strings ? [strings.t("title"), host.scannerName].filter(function(x) { return x !== "" }).join("  ·  ") : ""
          color: host ? host.dim : Commons.Color.foreground
          font.pixelSize: Style.font.caption
          font.letterSpacing: 2
          elide: Text.ElideRight
        }
        Row {
          spacing: Style.space(8)
          width: parent.width
          Rectangle {
            width: Style.space(9); height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: host ? host.statusColor : Commons.Color.accent
          }
          Label {
            width: parent.width - Style.space(17)
            text: host ? host.statusLine : ""
            font.pixelSize: Style.font.title
            font.bold: true
            color: host && host.phase === "error" ? host.bad : (host ? host.fg : Commons.Color.foreground)
            elide: Text.ElideRight
          }
        }
        Label {
          visible: host && !host.busy && host.phase !== "saved" && (host.missingTools !== "" || (host.scannerChecked && host.scannerName === ""))
          width: parent.width
          text: host && strings ? (host.missingTools !== "" ? strings.t("missingToolsHint") : strings.t("noScannerHint")) : ""
          color: host ? host.dim : Commons.Color.foreground
          wrapMode: Text.WordWrap
        }
      }

      PanelActionButton {
        visible: host && !host.windowOpen
        iconText: "󰖯"
        tooltipText: strings ? strings.t("popOut") : "Open in a window"
        foreground: host ? host.dim : Commons.Color.foreground
        anchors.verticalCenter: parent.verticalCenter
        onClicked: if (host) host.popOut()
      }
    }

    Grid {
      width: parent.width
      columns: 2
      columnSpacing: Style.space(14)
      rowSpacing: Style.space(10)
      enabled: host && !host.busy
      opacity: enabled ? 1 : 0.5

      Section { text: strings ? strings.t("sides") : ""; height: sidesGroup.height; verticalAlignment: Text.AlignVCenter }
      ButtonGroup {
        id: sidesGroup
        options: [{ value: "both", label: strings ? strings.t("bothSides") : "Both sides" }, { value: "front", label: strings ? strings.t("frontOnly") : "Front only" }]
        value: host ? host.sides : "both"
        onChanged: function(v) { if (host) host.sidesChoice = v }
      }

      Section { text: strings ? strings.t("color") : ""; height: colorGroup.height; verticalAlignment: Text.AlignVCenter }
      ButtonGroup {
        id: colorGroup
        options: [{ value: "auto", label: strings ? strings.t("auto") : "Auto" }, { value: "color", label: strings ? strings.t("colour") : "Colour" },
                  { value: "gray", label: strings ? strings.t("grey") : "Grey" }, { value: "bw", label: strings ? strings.t("bw") : "B&W" }]
        value: host ? host.colorMode : "auto"
        onChanged: function(v) { if (host) host.colorChoice = v }
      }

      Section { text: strings ? strings.t("quality") : ""; height: resGroup.height; verticalAlignment: Text.AlignVCenter }
      ButtonGroup {
        id: resGroup
        options: [{ value: "150", label: "150" }, { value: "300", label: "300 dpi" }, { value: "600", label: "600" }]
        value: host ? host.resolution : "300"
        onChanged: function(v) { if (host) host.resChoice = v }
      }

      Section { text: strings ? strings.t("afterScan") : ""; height: afterGroup.height; verticalAlignment: Text.AlignVCenter }
      ButtonGroup {
        id: afterGroup
        options: [{ value: "viewer", label: strings ? strings.t("afterViewer") : "View" }]
          .concat(host && host.hasArranger ? [{ value: "arranger", label: strings ? strings.t("afterArranger") : "Arrange" }] : [])
          .concat([{ value: "none", label: strings ? strings.t("afterNothing") : "Nothing" }])
        value: host ? host.afterScan : "viewer"
        onChanged: function(v) { if (host) host.setAfterScan(v) }
      }

      Section { text: strings ? strings.t("paperSize") : "PAPER"; height: paperGroup.height; verticalAlignment: Text.AlignVCenter }
      ButtonGroup {
        id: paperGroup
        options: [{ value: "auto", label: strings ? strings.t("auto") : "Auto" }, { value: "letter", label: strings ? strings.t("letter") : "Letter" }, { value: "legal", label: strings ? strings.t("legal") : "Legal" }]
        value: host ? host.paperSize : "auto"
        onChanged: function(v) { if (host) host.setPaperSize(v) }
      }

      Section { text: strings ? strings.t("multifeed") : "MULTIFEED"; height: multifeedGroup.height; verticalAlignment: Text.AlignVCenter }
      ButtonGroup {
        id: multifeedGroup
        options: [{ value: "stop", label: strings ? strings.t("multifeedStop") : "Stop" }, { value: "continue", label: strings ? strings.t("multifeedContinue") : "Continue" }, { value: "off", label: strings ? strings.t("off") : "Off" }]
        value: host ? host.multifeed : "stop"
        onChanged: function(v) { if (host) host.setMultifeed(v) }
      }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      Label {
        width: parent.width - skipBlankBtn.width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        text: strings ? strings.t("skipBlank") : "Skip blank pages"
        wrapMode: Text.WordWrap
      }
      Button {
        id: skipBlankBtn
        text: host && host.skipBlankOn ? (strings ? strings.t("on") : "On") : (strings ? strings.t("off") : "Off")
        onClicked: if (host) host.setSkipBlank(!host.skipBlankOn)
      }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      Label {
        width: parent.width - scanButtonBtn.width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        text: strings ? strings.t("scanButton") : "Scan button starts scan"
        wrapMode: Text.WordWrap
      }
      Button {
        id: scanButtonBtn
        text: host && host.scanButtonOn ? (strings ? strings.t("on") : "On") : (strings ? strings.t("off") : "Off")
        onClicked: if (host) host.setScanButton(!host.scanButtonOn)
      }
    }

    Column {
      width: parent.width
      spacing: Style.space(8)
      visible: host && host.paperlessOn

      Section { text: strings ? strings.t("paperless") : "PAPERLESS" }
      Row {
        width: parent.width
        spacing: Style.space(8)
        Label {
          width: parent.width - autoDeleteBtn.width - parent.spacing
          anchors.verticalCenter: parent.verticalCenter
          text: strings ? strings.t("autoDelete") : "Auto-delete after sending"
          wrapMode: Text.WordWrap
        }
        Button {
          id: autoDeleteBtn
          text: host && host.paperlessAutoDelete ? (strings ? strings.t("on") : "On") : (strings ? strings.t("off") : "Off")
          onClicked: if (host) host.setPaperlessAutoDelete(!host.paperlessAutoDelete)
        }
      }
      Row {
        width: parent.width
        spacing: Style.space(8)
        Label {
          width: parent.width - autoClearBtn.width - parent.spacing
          anchors.verticalCenter: parent.verticalCenter
          text: strings ? strings.t("autoClear") : "Auto-clear sent folder"
          wrapMode: Text.WordWrap
        }
        Button {
          id: autoClearBtn
          text: host && host.paperlessAutoClear ? (strings ? strings.t("on") : "On") : (strings ? strings.t("off") : "Off")
          onClicked: if (host) host.setPaperlessAutoClear(!host.paperlessAutoClear)
        }
      }
      Row {
        width: parent.width
        spacing: Style.space(8)
        visible: host && host.paperlessAutoClear
        Label {
          width: parent.width * 0.48
          anchors.verticalCenter: parent.verticalCenter
          text: strings ? strings.t("clearRetention") : "Keep sent files (days)"
          wrapMode: Text.WordWrap
        }
        ButtonGroup {
          width: parent.width * 0.52
          options: [
            { value: "Immediately", label: strings ? strings.t("retainNow") : "Now" },
            { value: "1 day", label: strings ? strings.t("retain1") : "1" },
            { value: "7 days", label: strings ? strings.t("retain7") : "7" },
            { value: "30 days", label: strings ? strings.t("retain30") : "30" }
          ]
          value: host ? host.paperlessClearRetention : "7 days"
          onChanged: function(v) { if (host) host.setPaperlessClearRetention(v) }
        }
      }
      Row {
        width: parent.width
        spacing: Style.space(8)
        visible: host && host.paperlessAutoClear
        Label {
          width: parent.width - clearDupBtn.width - parent.spacing
          anchors.verticalCenter: parent.verticalCenter
          text: strings ? strings.t("clearDuplicates") : "Also clear duplicates folder"
          wrapMode: Text.WordWrap
        }
        Button {
          id: clearDupBtn
          text: host && host.paperlessClearDuplicates ? (strings ? strings.t("on") : "On") : (strings ? strings.t("off") : "Off")
          onClicked: if (host) host.setPaperlessClearDuplicates(!host.paperlessClearDuplicates)
        }
      }
    }

    Button {
      width: parent.width
      bordered: true
      enabled: host && (host.busy || host.ready)
      text: host && host.busy ? (strings ? strings.t("cancel") : "Cancel") : (strings ? strings.t("scan") : "Scan")
      iconText: host && host.busy ? "󰜺" : "󰚫"
      iconSpinning: false
      tooltipText: host && host.busy ? "" : (strings ? strings.t("middleClickHint") : "")
      onClicked: {
        if (!host) return
        if (host.busy) host.cancelScan()
        else host.startScan()
      }
    }

    PanelSeparator { width: parent.width }

    Item {
      width: parent.width
      height: recentHeader.implicitHeight
      Section { id: recentHeader; text: strings ? strings.t("recent") : ""; anchors.verticalCenter: parent.verticalCenter }
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(4)
        PanelActionButton { iconText: "󰑐"; tooltipText: strings ? strings.t("refresh") : ""; foreground: host ? host.dim : Commons.Color.foreground; onClicked: if (host) host.refreshRecent() }
        PanelActionButton { iconText: "󰉋"; tooltipText: strings ? strings.t("openFolder") : ""; foreground: host ? host.dim : Commons.Color.foreground; onClicked: if (host) host.openFolder() }
      }
    }

    Label {
      visible: host && host.recent.length === 0
      width: parent.width
      text: host && strings ? strings.t("noScans").arg(host.shortDir) : ""
      color: host ? host.dim : Commons.Color.foreground
      wrapMode: Text.WordWrap
    }

    Column {
      width: parent.width
      spacing: Style.space(6)
      visible: host && host.recent.length > 0

      Repeater {
        model: host ? host.recent : []
        Rectangle {
          id: rowItem
          required property var modelData
          width: parent.width
          height: Style.space(64)
          radius: Style.cornerRadius
          color: rowMouse.containsMouse ? Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.07) : "transparent"
          border.width: host && modelData.path === host.lastSaved ? 1 : 0
          border.color: host ? Qt.rgba(host.accent.r, host.accent.g, host.accent.b, 0.6) : "transparent"

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (host) host.openFile(rowItem.modelData.path)
          }

          Rectangle {
            id: thumbBox
            x: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(40); height: Style.space(52)
            color: host ? Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.08) : "transparent"
            radius: Math.min(4, Style.cornerRadius)
            clip: true
            Image {
              anchors.fill: parent
              source: rowItem.modelData.thumb !== "" ? "file://" + rowItem.modelData.thumb : ""
              fillMode: Image.PreserveAspectCrop
              horizontalAlignment: Image.AlignHCenter
              verticalAlignment: Image.AlignTop
              asynchronous: true
              cache: false
              sourceSize.width: 80
            }
            Label {
              anchors.centerIn: parent
              visible: rowItem.modelData.thumb === ""
              text: "󰈦"
              color: host ? host.dim : Commons.Color.foreground
            }
          }

          Column {
            anchors.left: thumbBox.right
            anchors.leftMargin: Style.space(12)
            anchors.right: actions.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)
            Label {
              width: parent.width
              text: host ? host.baseName(rowItem.modelData.path) : ""
              elide: Text.ElideMiddle
            }
            Label {
              width: parent.width
              text: host && strings ? [rowItem.modelData.pages > 0 ? strings.tn("pages", rowItem.modelData.pages).arg(rowItem.modelData.pages) : "",
                     host.sizeText(rowItem.modelData.size), host.ageText(rowItem.modelData.mtime)]
                    .filter(function(x) { return x !== "" }).join("  ·  ") : ""
              color: host ? host.dim : Commons.Color.foreground
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          Row {
            id: actions
            anchors.right: parent.right
            anchors.rightMargin: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)
            PanelActionButton {
              visible: host && host.hasArranger
              iconText: "󰏫"; tooltipText: strings ? strings.t("edit") : ""; foreground: host ? host.dim : Commons.Color.foreground
              onClicked: if (host) host.editFile(rowItem.modelData.path)
            }
            PanelActionButton {
              iconText: "󰆏"; tooltipText: strings ? strings.t("copyPath") : ""; foreground: host ? host.dim : Commons.Color.foreground
              onClicked: if (host) host.copyPath(rowItem.modelData.path)
            }
            PanelActionButton {
              iconText: "󰩺"
              tooltipText: strings ? strings.t("delete") : ""
              foreground: host ? host.dim : Commons.Color.foreground
              hoverColor: host ? host.bad : Commons.Color.urgent
              onClicked: if (host) host.deleteClicked(rowItem.modelData.path)
            }
          }
        }
      }
    }

    Label {
      width: parent.width
      horizontalAlignment: Text.AlignRight
      text: host ? host.shortDir : ""
      color: host ? Qt.darker(host.fg, 2.0) : Commons.Color.foreground
      font.pixelSize: Style.font.caption
      elide: Text.ElideLeft
    }
  }

  ConfirmDialog {
    id: deleteConfirm
    anchors.fill: parent
    z: 10
    opened: host && host.pendingDelete !== ""
    focus: opened
    selectedIndex: 1
    message: host && strings ? strings.t("deleteMessage").arg(host.baseName(host.pendingDelete)) : ""
    confirmText: strings ? strings.t("deleteConfirm") : "Move to Trash"
    foreground: host ? host.fg : Commons.Color.foreground
    selectedText: host ? host.bad : Commons.Color.urgent
    fontFamily: host && host.bar ? host.bar.fontFamily : Style.font.family
    onCanceled: if (host) host.cancelDelete()
    onConfirmed: if (host) host.confirmDelete()
    onOpenedChanged: if (opened) { selectedIndex = 1; forceActiveFocus() }
    Keys.onPressed: function(event) { event.accepted = deleteConfirm.handleKey(event) }
  }
}
