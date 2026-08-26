import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  property var settings: ({})
  property string displayName: String(setting("connectionName", "") || "")
  property string server: String(setting("server", "") || "")
  property string username: String(setting("username", "") || "")

  // Reality: Pulse tun has an IPv4 address. PID is only a disconnect handle.
  property bool connected: false
  property bool installed: true
  property int pid: 0
  property string tunnelIp: ""
  property string lastError: ""
  property string statusText: "Disconnected"
  property bool needsPassword: false
  property bool passwordSaved: false
  property bool checkingPassword: false

  // -1 follow tun, 0 want down, 1 want up. Same meaning as omarchy.tailscale.
  property int _desired: -1
  property bool _connectAfterPasswordCheck: false
  property string _pendingPassword: ""
  property string _secretLabel: ""
  property bool _savingOnConnect: false
  property string _statusOutput: ""
  property string _actionOutput: ""
  property string _lookupServer: ""
  property string _clearServer: ""
  property bool _skipLookup: false

  readonly property bool configured: server !== "" && username !== ""
  readonly property bool connecting: _desired === 1
  readonly property bool disconnecting: _desired === 0
  readonly property bool active: _desired === -1 ? connected : (_desired === 1)
  readonly property bool busy: _desired !== -1 || connectProc.running || disconnectProc.running
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 5, 2, 60)

  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    return url.replace(/^file:\/\//, "").replace(/\/$/, "")
  }
  readonly property string helperPath: pluginDir + "/bin/pulse-secure-ivanti"

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    if (n < min) n = min
    if (n > max) n = max
    return n
  }

  function helper() {
    return helperPath
  }

  function parseJson(raw) {
    try {
      var parsed = JSON.parse(String(raw || ""))
      if (parsed && typeof parsed === "object") return parsed
    } catch (e) {
    }
    return null
  }

  function applySnapshot(parsed) {
    if (!parsed) return
    connected = parsed.tunUp === true
    tunnelIp = String(parsed.tunnelIp || "")
    if (parsed.installed !== undefined) installed = parsed.installed === true
    var nextPid = parseInt(String(parsed.pid || 0), 10)
    pid = isFinite(nextPid) && nextPid > 0 ? nextPid : 0
    if (parsed.saved === true) {
      passwordSaved = true
      needsPassword = false
    } else if (parsed.saved === false) {
      passwordSaved = false
    }
    if (parsed.needsPassword === true) {
      passwordSaved = false
      needsPassword = true
    }
    if (_desired !== -1 && connected === (_desired === 1)) {
      _desired = -1
      lastError = ""
      settleTimer.stop()
      watchdogTimer.stop()
    }
    syncStatusText()
  }

  function syncStatusText() {
    if (!configured) statusText = "Sign in"
    else if (_desired === 1) statusText = "Connecting\u2026"
    else if (_desired === 0) statusText = "Disconnecting\u2026"
    else if (connected) statusText = "Connected"
    else statusText = "Disconnected"
  }

  function beginDesired(want) {
    _desired = want
    lastError = want === 1 ? "" : lastError
    syncStatusText()
    settleTimer.restart()
    watchdogTimer.restart()
  }

  function revertToReality(message) {
    _desired = -1
    settleTimer.stop()
    watchdogTimer.stop()
    if (message) lastError = message
    syncStatusText()
    refresh()
  }

  function refresh() {
    if (statusProc.running) return
    _statusOutput = ""
    statusProc.command = server !== "" ? [helper(), "status", server] : [helper(), "status"]
    statusProc.running = true
  }

  function lookupPassword() {
    if (!configured || passwordProc.running || _skipLookup) return
    _lookupServer = server
    passwordProc.command = [helper(), "password-status", server]
    passwordProc.running = true
  }

  function ignoreNextLookup() {
    _skipLookup = true
    _connectAfterPasswordCheck = false
    checkingPassword = false
    if (passwordProc.running) passwordProc.running = false
  }

  function connectVpn() {
    if (!configured) {
      needsPassword = true
      return
    }
    if (connected || _desired !== -1 || connectProc.running || disconnectProc.running) return
    lastError = ""
    if (!passwordSaved) {
      checkingPassword = true
      _connectAfterPasswordCheck = true
      lookupPassword()
      return
    }
    startConnect(false)
  }

  function startConnect(saveFromStdin, nextServer, nextUser) {
    var useServer = String(nextServer || server || "").trim()
    var useUser = String(nextUser || username || "").trim()
    if (useServer === "" || useUser === "" || connectProc.running) return
    beginDesired(1)
    needsPassword = false
    _savingOnConnect = saveFromStdin === true
    _actionOutput = ""
    var cmd = [helper(), "connect", useServer, useUser]
    if (_savingOnConnect) {
      cmd.push("--save")
      var label = String(_secretLabel || displayName || "").trim()
      if (label !== "") {
        cmd.push("--label")
        cmd.push(label)
      }
    }
    connectProc.command = cmd
    connectProc.stdinEnabled = _savingOnConnect
    connectProc.running = true
  }

  function savePassword(pw, label, nextServer, nextUser) {
    var value = String(pw || "")
    var useServer = String(nextServer || server || "").trim()
    var useUser = String(nextUser || username || "").trim()
    if (value === "" || useServer === "" || useUser === "" || connectProc.running || _desired !== -1) return
    _skipLookup = false
    _pendingPassword = value
    _secretLabel = String(label || displayName || "").trim()
    lastError = ""
    startConnect(true, useServer, useUser)
  }

  function clearPassword(targetServer) {
    var value = String(targetServer || server || "").trim()
    if (value === "" || clearProc.running) return
    _clearServer = value
    clearProc.command = [helper(), "clear-password", value]
    clearProc.running = true
    if (value === server) {
      passwordSaved = false
      needsPassword = configured
    }
  }

  function disconnectVpn() {
    if (_desired === 0 || disconnectProc.running) return
    if (!connected && _desired !== 1 && !connectProc.running) return
    if (connectProc.running) connectProc.running = false
    checkingPassword = false
    _connectAfterPasswordCheck = false
    _pendingPassword = ""
    beginDesired(0)
    _actionOutput = ""
    disconnectProc.command = server !== "" ? [helper(), "disconnect", server] : [helper(), "disconnect"]
    disconnectProc.running = true
  }

  function cancelConnect() {
    if (_desired !== 1 && !checkingPassword && !connectProc.running) return
    disconnectVpn()
    if (!disconnectProc.running && _desired !== 0) {
      checkingPassword = false
      _connectAfterPasswordCheck = false
      revertToReality("Cancelled")
    }
  }

  function handleConnectExit(exitCode) {
    var parsed = parseJson(connectOut.text || _actionOutput)
    applySnapshot(parsed)
    // Watchdog or disconnect-to-cancel already moved us off "want up".
    if (_desired !== 1) return
    if (exitCode === 0) {
      lastError = ""
      revertToReality("")
      return
    }
    if (parsed && parsed.needsPassword === true) {
      needsPassword = true
      passwordSaved = false
      revertToReality("")
      return
    }
    var message = parsed && parsed.error ? String(parsed.error) : "Connection failed. Check password."
    revertToReality(message)
  }

  function handleDisconnectExit(exitCode) {
    var parsed = parseJson(disconnectOut.text || _actionOutput)
    applySnapshot(parsed)
    if (_desired !== 0) return
    if (exitCode === 0) {
      lastError = ""
      revertToReality("")
      return
    }
    var message = parsed && parsed.error ? String(parsed.error) : "Disconnect timed out"
    revertToReality(message)
  }

  onServerChanged: {
    if (_skipLookup) {
      _skipLookup = false
      syncStatusText()
      return
    }
    if (!configured) {
      passwordSaved = false
      checkingPassword = false
      _connectAfterPasswordCheck = false
      syncStatusText()
      return
    }
    if (_desired !== -1 || connectProc.running || _savingOnConnect || _pendingPassword !== "") {
      syncStatusText()
      return
    }
    checkingPassword = true
    lookupPassword()
    syncStatusText()
  }

  onUsernameChanged: syncStatusText()

  Timer {
    id: startupPassword
    interval: 200
    repeat: false
    running: true
    onTriggered: {
      if (!root.configured) {
        root.syncStatusText()
        return
      }
      root.checkingPassword = true
      root.lookupPassword()
    }
  }

  Timer {
    id: refreshTimer
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: settleTimer
    interval: 500
    repeat: true
    running: false
    onTriggered: root.refresh()
  }

  Timer {
    id: watchdogTimer
    interval: 20000
    repeat: false
    onTriggered: {
      if (root._desired === -1) return
      if (connectProc.running) connectProc.running = false
      if (disconnectProc.running) disconnectProc.running = false
      var message = root._desired === 1 ? "Connection timed out" : "Disconnect timed out"
      root.revertToReality(message)
    }
  }

  Process {
    id: statusProc
    running: false
    command: []
    stdout: StdioCollector {
      id: statusOut
      waitForEnd: true
      onStreamFinished: root._statusOutput = text
    }
    onExited: function() {
      root.applySnapshot(root.parseJson(statusOut.text || root._statusOutput || ""))
    }
  }

  Process {
    id: connectProc
    running: false
    command: []
    stdinEnabled: false
    stdout: StdioCollector {
      id: connectOut
      waitForEnd: true
      onStreamFinished: root._actionOutput = text
    }
    onStarted: {
      if (!root._savingOnConnect) return
      connectProc.write(root._pendingPassword)
      root._pendingPassword = ""
      connectProc.stdinEnabled = false
    }
    onExited: function(exitCode) {
      connectProc.stdinEnabled = false
      root._savingOnConnect = false
      root._pendingPassword = ""
      root._secretLabel = ""
      root.handleConnectExit(exitCode)
    }
  }

  Process {
    id: disconnectProc
    running: false
    command: []
    stdout: StdioCollector {
      id: disconnectOut
      waitForEnd: true
      onStreamFinished: root._actionOutput = text
    }
    onExited: function(exitCode) {
      root.handleDisconnectExit(exitCode)
    }
  }

  Process {
    id: passwordProc
    running: false
    command: []
    stdout: StdioCollector {
      id: passwordOut
      waitForEnd: true
      onStreamFinished: root._statusOutput = text
    }
    onExited: function() {
      var parsed = root.parseJson(passwordOut.text || "")
      root.checkingPassword = false
      var saved = parsed && parsed.saved === true
      if (root._lookupServer !== root.server) {
        root._connectAfterPasswordCheck = false
        return
      }
      root.passwordSaved = saved
      if (saved) root.needsPassword = false
      if (root._connectAfterPasswordCheck) {
        root._connectAfterPasswordCheck = false
        if (saved) root.startConnect(false)
        else root.needsPassword = true
      } else if (!saved && !root.connected && root.configured && root._desired === -1) {
        root.needsPassword = true
      }
    }
  }

  Process {
    id: clearProc
    running: false
    command: []
  }
}
