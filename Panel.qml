import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "reinier.pulse-secure-ivanti"
  ipcTarget: "reinier.pulse-secure-ivanti"
  manageIpc: false

  property bool editingAccount: false

  readonly property color barForeground: bar ? bar.foreground : Color.foreground
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color iconColor: vpn.active ? foreground : dim
  readonly property color barIconColor: vpn.active ? barForeground : Qt.darker(barForeground, 1.8)
  readonly property bool busy: vpn.busy
  readonly property bool showLogin: !vpn.connecting && !vpn.disconnecting && !vpn.checkingPassword && (
    !vpn.configured || editingAccount || (vpn.needsPassword && !vpn.active)
  )

  readonly property string heroTitle: {
    var name = String(vpn.displayName || "").trim()
    if (name === "") return "Pulse Secure"
    if (/vpn/i.test(name)) return name
    return name + " VPN"
  }

  readonly property string heroPhrase: {
    if (!vpn.configured && !vpn.connecting) return "Sign in to Pulse Secure"
    if (editingAccount) return "Update account"
    if (vpn.disconnecting) return vpn.statusText
    if (vpn.connecting) return vpn.statusText
    if (vpn.connected && vpn.tunnelIp !== "") return "Connected \u00b7 " + vpn.tunnelIp
    return vpn.statusText
  }

  function persistAccount(values) {
    var entry = { id: root.moduleName }
    var existing
    for (existing in root.settings) {
      if (existing !== "id") entry[existing] = root.settings[existing]
    }
    var key
    for (key in values) {
      if (values[key] === "" || values[key] === null || values[key] === undefined)
        delete entry[key]
      else
        entry[key] = values[key]
    }
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function fillLoginFields() {
    nameField.text = vpn.displayName
    serverField.text = vpn.server
    userField.text = vpn.username
    passField.text = ""
  }

  function focusLoginField() {
    if (String(nameField.text || "").trim() === "") nameField.forceActiveFocus()
    else if (String(serverField.text || "").trim() === "") serverField.forceActiveFocus()
    else if (String(userField.text || "").trim() === "") userField.forceActiveFocus()
    else passField.forceActiveFocus()
  }

  function submitLogin() {
    var name = String(nameField.text || "").trim()
    var nextServer = String(serverField.text || "").trim()
    var user = String(userField.text || "").trim()
    var pw = String(passField.text || "")
    if (name === "" || nextServer === "" || user === "" || pw === "") {
      vpn.lastError = "Name, server, username, and password are required."
      return
    }
    if (vpn.busy) return
    vpn.lastError = ""
    var oldServer = vpn.server
    vpn.ignoreNextLookup()
    if (oldServer !== "" && oldServer !== nextServer) vpn.clearPassword(oldServer)
    persistAccount({ connectionName: name, server: nextServer, username: user })
    editingAccount = false
    vpn.savePassword(pw, name, nextServer, user)
  }

  function startEditAccount() {
    editingAccount = true
    fillLoginFields()
    Qt.callLater(function() { nameField.forceActiveFocus() })
  }

  function cancelEditAccount() {
    editingAccount = false
    vpn.lastError = ""
    fillLoginFields()
    Qt.callLater(function() { panelBody.forceActiveFocus() })
  }

  function signOut() {
    var oldServer = vpn.server
    if (vpn.active || vpn.connecting) vpn.disconnectVpn()
    vpn.clearPassword(oldServer)
    persistAccount({ connectionName: "", server: "", username: "" })
    editingAccount = false
    vpn.lastError = ""
    fillLoginFields()
    Qt.callLater(function() { nameField.forceActiveFocus() })
  }

  function toggleConnect() {
    if (!vpn.configured || editingAccount) {
      if (!root.opened) root.open()
      return
    }
    if (vpn.active) vpn.disconnectVpn()
    else vpn.connectVpn()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    vpn.refresh()
    if (showLogin) {
      fillLoginFields()
      Qt.callLater(function() { root.focusLoginField() })
    } else {
      Qt.callLater(function() { panelBody.forceActiveFocus() })
    }
  }

  onShowLoginChanged: if (opened && showLogin) {
    if (String(nameField.text || "") === "" && String(serverField.text || "") === "")
      fillLoginFields()
    Qt.callLater(function() { root.focusLoginField() })
  }

  Service {
    id: vpn
    settings: root.settings
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function toggleConnect(): string { root.toggleConnect(); return "ok" }
    function status(): string { return vpn.statusText }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: vpn.configured ? (root.heroTitle + " \u00b7 " + vpn.statusText) : "Pulse Secure \u00b7 Sign in"
    iconComponent: Component {
      Text {
        text: vpn.active ? "\uDB86\uDE79" : "\uDB86\uDE78"
        color: root.barIconColor
        font.family: root.fontFamily
        font.pixelSize: Style.space(11)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.toggleConnect()
      else if (buttonCode === Qt.MiddleButton) vpn.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panelBody
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(480))

    Item {
      id: panelBody
      anchors.fill: parent
      focus: true
      Keys.onPressed: function(event) {
        var typing = nameField.activeFocus || serverField.activeFocus || userField.activeFocus || passField.activeFocus
        if (event.key === Qt.Key_Escape) {
          if (root.editingAccount) root.cancelEditAccount()
          else root.close()
          event.accepted = true
        } else if (typing) {
          return
        } else if (event.text === "t" || event.text === "T") root.toggleConnect()
        else if (event.text === "c" || event.text === "C") vpn.cancelConnect()
        else if (event.text === "r" || event.text === "R") vpn.refresh()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          if (root.showLogin) root.submitLogin()
          else if (vpn.connecting) vpn.cancelConnect()
          else root.toggleConnect()
        }
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          Item {
            width: parent.width
            implicitHeight: hero.implicitHeight

            PanelHero {
              id: hero
              width: parent.width
              title: root.heroTitle
              meta: root.heroPhrase
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: vpn.active ? 1.0 : 0.4
              iconComponent: Component {
                Text {
                  text: vpn.active ? "\uDB86\uDE79" : "\uDB86\uDE78"
                  color: root.iconColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                }
              }

              trailingControl: vpn.configured && !root.editingAccount ? powerSwitchComponent : null
            }
          }

          Text {
            visible: !vpn.installed
            width: parent.width - Style.space(16)
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Pulse Secure is not installed. This widget needs pulselauncher at /opt/pulsesecure/bin/pulselauncher."
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Text {
            visible: vpn.lastError !== "" && !vpn.connecting && !vpn.disconnecting
            width: parent.width - Style.space(16)
            anchors.horizontalCenter: parent.horizontalCenter
            text: vpn.lastError
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Column {
            visible: vpn.connecting || vpn.checkingPassword || vpn.disconnecting
            width: parent.width
            spacing: Style.space(8)

            PanelSeparator { foreground: root.foreground }

            RowLayout {
              width: parent.width - Style.space(16)
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(8)

              Text {
                text: vpn.disconnecting
                  ? "Closing VPN connection\u2026"
                  : (vpn.checkingPassword ? "Checking saved password\u2026" : "Establishing VPN connection\u2026")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                Layout.fillWidth: true
              }
            }

            CursorSurface {
              visible: !vpn.disconnecting
              width: parent.width
              foreground: root.foreground
              implicitHeight: cancelBtn.implicitHeight + Style.spacing.xl

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: vpn.cancelConnect()
              }

              Text {
                id: cancelBtn
                anchors.centerIn: parent
                text: "Cancel"
                color: root.urgent
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }
            }
          }

          Column {
            visible: root.showLogin
            width: parent.width
            spacing: Style.space(8)

            PanelSeparator { foreground: root.foreground }

            PanelSectionHeader {
              text: vpn.configured && !root.editingAccount ? "PASSWORD" : "ACCOUNT"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            TextField {
              id: nameField
              width: parent.width - Style.space(16)
              anchors.horizontalCenter: parent.horizontalCenter
              foreground: root.foreground
              font.family: root.fontFamily
              placeholderText: "Name"
              onAccepted: serverField.forceActiveFocus()
            }

            TextField {
              id: serverField
              width: parent.width - Style.space(16)
              anchors.horizontalCenter: parent.horizontalCenter
              foreground: root.foreground
              font.family: root.fontFamily
              placeholderText: "Server"
              onAccepted: userField.forceActiveFocus()
            }

            TextField {
              id: userField
              width: parent.width - Style.space(16)
              anchors.horizontalCenter: parent.horizontalCenter
              foreground: root.foreground
              font.family: root.fontFamily
              placeholderText: "Username"
              onAccepted: passField.forceActiveFocus()
            }

            TextField {
              id: passField
              width: parent.width - Style.space(16)
              anchors.horizontalCenter: parent.horizontalCenter
              foreground: root.foreground
              font.family: root.fontFamily
              placeholderText: "Password"
              password: true
              onAccepted: root.submitLogin()
            }

            CursorSurface {
              width: parent.width
              foreground: root.foreground
              implicitHeight: saveBtnText.implicitHeight + Style.spacing.xl

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.submitLogin()
              }

              Text {
                id: saveBtnText
                anchors.centerIn: parent
                text: vpn.configured && !root.editingAccount ? "Save & Connect" : "Sign in"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }
            }

            Text {
              width: parent.width - Style.space(16)
              anchors.horizontalCenter: parent.horizontalCenter
              text: "Password is stored securely in your system keyring."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Math.max(8, Style.font.caption - 2)
              wrapMode: Text.WordWrap
            }

            CursorSurface {
              visible: root.editingAccount
              width: parent.width
              foreground: root.foreground
              implicitHeight: cancelEditText.implicitHeight + Style.spacing.lg

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.cancelEditAccount()
              }

              Text {
                id: cancelEditText
                anchors.centerIn: parent
                text: "Cancel"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            CursorSurface {
              visible: vpn.configured
              width: parent.width
              foreground: root.foreground
              implicitHeight: signOutText.implicitHeight + Style.spacing.lg

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.signOut()
              }

              Text {
                id: signOutText
                anchors.centerIn: parent
                text: "Sign out"
                color: root.urgent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          Column {
            visible: vpn.configured && !vpn.active && !root.showLogin && !vpn.checkingPassword
            width: parent.width
            spacing: Style.space(8)

            PanelSeparator { foreground: root.foreground }

            CursorSurface {
              width: parent.width
              foreground: root.foreground
              implicitHeight: connectBtn.implicitHeight + Style.spacing.xl

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleConnect()
              }

              Text {
                id: connectBtn
                anchors.centerIn: parent
                text: vpn.displayName !== "" ? "Connect to " + vpn.displayName : "Connect"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }
            }

            DetailRow { visible: vpn.displayName !== ""; label: "Name"; value: vpn.displayName }
            DetailRow { label: "Server"; value: vpn.server }
            DetailRow { label: "Username"; value: vpn.username }

            CursorSurface {
              width: parent.width
              foreground: root.foreground
              implicitHeight: changeAccountText.implicitHeight + Style.spacing.lg

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.startEditAccount()
              }

              Text {
                id: changeAccountText
                anchors.centerIn: parent
                text: "Change account"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          Column {
            visible: vpn.connected && !vpn.disconnecting && !root.editingAccount
            width: parent.width
            spacing: Style.space(8)

            PanelSeparator { foreground: root.foreground }

            DetailRow { label: "Status"; value: vpn.statusText }

            DetailRow {
              visible: vpn.tunnelIp !== ""
              label: "Tunnel IP"
              value: vpn.tunnelIp
            }

            DetailRow { visible: vpn.displayName !== ""; label: "Name"; value: vpn.displayName }
            DetailRow { label: "Server"; value: vpn.server }
            DetailRow { label: "Username"; value: vpn.username }

            CursorSurface {
              width: parent.width
              foreground: root.foreground
              implicitHeight: discBtn.implicitHeight + Style.spacing.xl

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleConnect()
              }

              Text {
                id: discBtn
                anchors.centerIn: parent
                text: "Disconnect"
                color: root.urgent
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }
            }

            CursorSurface {
              width: parent.width
              foreground: root.foreground
              implicitHeight: connectedChangeText.implicitHeight + Style.spacing.lg

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.startEditAccount()
              }

              Text {
                id: connectedChangeText
                anchors.centerIn: parent
                text: "Change account"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          CursorSurface {
            width: parent.width
            foreground: root.foreground
            implicitHeight: refreshRow.implicitHeight + Style.spacing.lg

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: vpn.refresh()
            }

            Row {
              id: refreshRow
              anchors.centerIn: parent
              spacing: Style.space(6)

              Text {
                text: "\uF0450"
                color: vpn.connecting ? root.foreground : root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Text {
                text: "Refresh"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }
    }
  }

  Component {
    id: powerSwitchComponent
    ToggleSwitch {
      id: powerSwitch
      checked: vpn.active
      busy: root.busy
      foreground: root.foreground
      onToggled: root.toggleConnect()

      PanelToolTip {
        visible: powerSwitch.containsMouse
        text: vpn.active ? "Disconnect" : "Connect"
        fontFamily: root.fontFamily
      }
    }
  }

  component DetailRow: RowLayout {
    property string label: ""
    property string value: ""

    width: parent.width - Style.space(16)
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: Style.space(8)

    Text {
      text: label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      Layout.preferredWidth: implicitWidth + Style.space(8)
    }

    Text {
      text: value
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
    }
  }
}
