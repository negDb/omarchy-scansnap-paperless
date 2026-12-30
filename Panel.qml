import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// ScanSnap panel. Runs the bundled `scansnap` script: to find the scanner, to
// scan (it reports progress as "@..." lines) and to list recent PDFs with
// cached thumbnails. Commands are always argument arrays, never shell strings,
// and everything read back (file names, scanner messages) is shown as plain text.
Panel {
  id: root
  moduleName: "io.github.negdb.scansnap-paperless"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string script: String(Qt.resolvedUrl("scansnap")).replace(/^file:\/\//, "")
  readonly property string uploader: String(Qt.resolvedUrl("paperless-upload")).replace(/^file:\/\//, "")
  readonly property string buttonScript: String(Qt.resolvedUrl("scan-button")).replace(/^file:\/\//, "")

  // ------------------------------------------------------------ settings
  readonly property string outputDir: {
    var v = String(setting("outputDir", "~/Documents/ScanSnap")).trim()
    if (v === "" || v.length > 512 || /[\n\r\t]/.test(v)) v = "~/Documents/ScanSnap"
    return v.replace(/^~(?=\/|$)/, home).replace(/\/+$/, "")
  }
  readonly property string shortDir: home !== "" && outputDir.indexOf(home + "/") === 0 ? "~" + outputDir.slice(home.length) : outputDir
  readonly property string ocrLanguage: {
    var v = String(setting("ocrLanguage", "eng")).trim()
    return /^[a-z_]{3,8}(\+[a-z_]{3,8})*$/.test(v) ? v : "eng"
  }
  readonly property int recentCount: Math.max(3, Math.min(12, parseInt(setting("recentCount", 6), 10) || 6))
  readonly property bool paperlessOn: {
    var v = String(setting("paperlessEnabled", "Off")).trim().toLowerCase()
    return v === "on" || v === "true" || v === "1" || v === "yes"
  }
  readonly property string paperlessUrl: String(setting("paperlessUrl", "")).trim().replace(/\/+$/, "")
  readonly property string paperlessTokenFile: {
    var v = String(setting("paperlessTokenFile", "~/.config/scansnap/paperless-token")).trim()
    if (v === "" || v.length > 512 || /[\n\r\t]/.test(v)) v = "~/.config/scansnap/paperless-token"
    return v.replace(/^~(?=\/|$)/, home)
  }
  readonly property string paperlessTags: String(setting("paperlessTags", "")).trim()
  readonly property string paperlessCorrespondent: String(setting("paperlessCorrespondent", "")).trim()
  readonly property string paperlessDocumentType: String(setting("paperlessDocumentType", "")).trim()
  readonly property string paperlessAfterUpload: String(setting("paperlessAfterUpload", "Archive to sent folder")) === "Delete" ? "delete" : "archive"
  readonly property bool paperlessAutoDelete: {
    var v = String(setting("paperlessAutoDelete", "Off")).trim().toLowerCase()
    return v === "on" || v === "true" || v === "1" || v === "yes" || paperlessAfterUpload === "delete"
  }
  readonly property bool paperlessAutoClear: {
    var v = String(setting("paperlessAutoClear", "Off")).trim().toLowerCase()
    return v === "on" || v === "true" || v === "1" || v === "yes"
  }
  readonly property string paperlessClearRetention: {
    var v = String(setting("paperlessClearRetention", "7 days")).trim()
    return (v === "Immediately" || v === "1 day" || v === "7 days" || v === "30 days") ? v : "7 days"
  }
  readonly property bool paperlessClearDuplicates: {
    var v = String(setting("paperlessClearDuplicates", "Off")).trim().toLowerCase()
    return v === "on" || v === "true" || v === "1" || v === "yes"
  }
  readonly property bool scanButtonOn: {
    var v = String(setting("scanButtonEnabled", "Off")).trim().toLowerCase()
    return v === "on" || v === "true" || v === "1" || v === "yes"
  }
  function setScanButton(on) {
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "scanButtonEnabled", on ? "On" : "Off"])
  }
  function setPaperlessAutoDelete(on) {
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "paperlessAutoDelete", on ? "On" : "Off"])
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "paperlessAfterUpload", on ? "Delete" : "Archive to sent folder"])
  }
  function setPaperlessAutoClear(on) {
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "paperlessAutoClear", on ? "On" : "Off"])
    if (on) clearSent()
  }
  function setPaperlessClearRetention(v) {
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "paperlessClearRetention", v])
    Qt.callLater(root.clearSent)
  }
  function setPaperlessClearDuplicates(on) {
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "paperlessClearDuplicates", on ? "On" : "Off"])
    Qt.callLater(root.clearSent)
  }
  // "After a scan" is chosen in the panel and saved to the bar settings, so it sticks.
  property string afterChoice: ""
  readonly property var afterLabels: ({ "viewer": "Open in viewer", "arranger": "Open in PDF Arranger", "none": "Do nothing" })
  readonly property string afterScan: {
    if (afterChoice !== "") return afterChoice
    var v = String(setting("afterScan", "Open in viewer"))
    return v === "Open in PDF Arranger" ? "arranger" : v === "Do nothing" ? "none" : "viewer"
  }
  function setAfterScan(v) {
    if (!(v in afterLabels)) return
    afterChoice = v
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "afterScan", afterLabels[v]])
  }

  // Panel choices start from the settings and last for the session.
  property string sidesChoice: ""
  property string colorChoice: ""
  property string resChoice: ""
  readonly property string sides: sidesChoice || (String(setting("sides", "Both sides")) === "Front only" ? "front" : "both")
  readonly property string colorMode: colorChoice || ({ "Colour": "color", "Grey": "gray", "Black & white": "bw" })[String(setting("color", "Auto"))] || "auto"
  readonly property string resolution: resChoice || (String(setting("resolution", "300 dpi")).match(/^(150|300|600)/) || ["", "300"])[1]
  property string paperChoice: ""
  property string multifeedChoice: ""
  property string skipBlankChoice: ""
  readonly property string paperSize: {
    if (paperChoice !== "") return paperChoice
    var v = String(setting("paperSize", "Auto"))
    return v === "Letter" ? "letter" : v === "Legal" ? "legal" : "auto"
  }
  readonly property string multifeed: {
    if (multifeedChoice !== "") return multifeedChoice
    var v = String(setting("multifeed", "Stop"))
    return v === "Continue" ? "continue" : v === "Off" ? "off" : "stop"
  }
  readonly property bool skipBlankOn: {
    if (skipBlankChoice !== "") return skipBlankChoice === "on"
    var v = String(setting("skipBlankPages", "Off")).trim().toLowerCase()
    return v === "on" || v === "true" || v === "1" || v === "yes"
  }
  function setPaperSize(v) {
    if (v !== "auto" && v !== "letter" && v !== "legal") return
    paperChoice = v
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "paperSize", v === "letter" ? "Letter" : v === "legal" ? "Legal" : "Auto"])
  }
  function setMultifeed(v) {
    if (v !== "stop" && v !== "continue" && v !== "off") return
    multifeedChoice = v
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "multifeed", v === "continue" ? "Continue" : v === "off" ? "Off" : "Stop"])
  }
  function setSkipBlank(on) {
    skipBlankChoice = on ? "on" : "off"
    Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "skipBlankPages", on ? "On" : "Off"])
  }

  // ------------------------------------------------------------ state
  property string scannerName: ""     // e.g. "ScanSnap S1500"
  property string scannerDevice: ""   // e.g. "fujitsu:ScanSnap iX500:3871"
  property bool scannerChecked: false
  property string missingTools: ""
  property bool hasArranger: false
  property bool scanButtonUnsupported: false
  property bool buttonSeenIdle: false
  property string buttonLast: ""
  property string buttonLastResult: ""
  property int buttonFailCount: 0
  property int buttonPollMs: 1000
  property double buttonPollStarted: 0
  property double buttonPressMs: 0
  property bool pendingScan: false

  property string phase: "idle"      // idle | scanning | processing | ocr | saved | error | cancelled
  property int pageCount: 0
  property string message: ""
  property string lastSaved: ""
  property double phaseMs: 0
  property var recent: []
  property double nowMs: Date.now()
  property var uploadQueue: []
  property string uploadingPath: ""
  property bool windowOpen: false
  property string lastUploadStatus: ""

  readonly property bool busy: phase === "scanning" || phase === "processing" || phase === "ocr"
  readonly property bool ready: scannerName !== "" && missingTools === ""
  // Green "Ready to scan" (and the brief Saved/Cancelled lines). Sensor polling
  // runs only in this state: never while missing, warning, busy, or in error.
  readonly property bool scanButtonWatch: scanButtonOn && !scanButtonUnsupported
    && scannerChecked && scannerName !== "" && missingTools === ""
    && !busy && !scanProc.running && phase !== "error"
  readonly property bool scanButtonSeek: scanButtonOn && scannerChecked && scannerName === ""
    && !busy && !scanProc.running

  readonly property color good: "#7fb77e"
  readonly property color bad: Commons.Color.urgent
  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(fg, 1.5)
  readonly property color accent: Commons.Color.accent

  readonly property string statusLine: {
    if (missingTools !== "") return strings.t("missingTools").arg(missingTools)
    if (phase === "scanning") return pageCount > 0 ? strings.tn("scanningPage", pageCount).arg(pageCount) : strings.t("scanning")
    if (phase === "processing") return strings.t("processing")
    if (phase === "ocr") return strings.t("ocr")
    if (phase === "saved") return strings.tn("saved", pageCount).arg(pageCount)
    if (phase === "error") return message || strings.t("failed")
    if (phase === "cancelled") return strings.t("cancelled")
    if (!scannerChecked) return strings.t("checking")
    return scannerName !== "" ? strings.t("ready") : strings.t("noScanner")
  }
  readonly property color statusColor: phase === "error" || (scannerChecked && scannerName === "" && !busy) || missingTools !== "" ? bad
    : busy ? accent : good

  readonly property string tooltip: busy ? strings.t("tooltip").arg(statusLine) : strings.t("tooltipIdle")

  // ------------------------------------------------------------ open/close
  function openFromHotkey() {
    if (root.windowOpen) { checkScanner(); refreshRecent(); clearSent(); return }
    root.controller.show(); checkScanner(); refreshRecent(); clearSent()
  }
  function open() { openFromHotkey() }
  function close() { root.controller.hide() }
  function toggle() { if (root.opened) close(); else openFromHotkey() }
  function popOut() {
    root.controller.hide()
    root.windowOpen = true
    checkScanner()
    refreshRecent()
    clearSent()
    Quickshell.execDetached(["hyprctl", "dispatch", "setfloating", "title:^(ScanSnap \\+ Paperless)$"])
  }
  function closeWindow() { root.windowOpen = false }
  function clearSent() {
    if (!root.paperlessAutoClear || clearProc.running) return
    clearProc.command = [
      "env",
      "SCAN_OUTPUT_DIR=" + root.outputDir,
      "PAPERLESS_AUTO_CLEAR=On",
      "PAPERLESS_CLEAR_RETENTION=" + root.paperlessClearRetention,
      "PAPERLESS_CLEAR_DUPLICATES=" + (root.paperlessClearDuplicates ? "On" : "Off"),
      "bash", root.uploader, "--clear-sent"
    ]
    clearProc.running = true
  }
  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function checkScanner() {
    if (busy || scanProc.running || buttonProc.running) return
    if (!toolsProc.running) toolsProc.running = true
    if (!listProc.running) listProc.running = true
  }
  function markScannerGone() {
    scannerName = ""
    scannerDevice = ""
    scannerChecked = true
    scanButtonUnsupported = false
    buttonSeenIdle = false
    buttonLast = ""
    buttonFailCount = 0
  }
  function pollScanButton() {
    if (!scanButtonWatch || buttonProc.running || scanProc.running || listProc.running || pendingScan) return
    buttonLastResult = ""
    buttonPollStarted = Date.now()
    buttonProc.command = scannerDevice !== "" ? ["bash", root.buttonScript, scannerDevice] : ["bash", root.buttonScript]
    buttonProc.running = true
    buttonKillTimer.restart()
  }
  function handleScanButtonResult(result) {
    buttonLastResult = result
    if (result === "gone") { markScannerGone(); return }
    if (result === "unsupported") { scanButtonUnsupported = true; return }
    if (result !== "idle" && result !== "pressed") {
      buttonFailCount += 1
      if (buttonFailCount >= 3) markScannerGone()
      return
    }
    buttonFailCount = 0
    var elapsed = Date.now() - buttonPollStarted
    buttonPollMs = elapsed > 800 ? 2000 : 1000
    if (!scanButtonWatch) return
    if (!buttonSeenIdle) {
      if (result === "idle") buttonSeenIdle = true
      buttonLast = result
      return
    }
    var rising = result === "pressed" && buttonLast !== "pressed"
    buttonLast = result
    if (!rising) return
    if (uploadProc.running || uploadQueue.length > 0) return
    if (Date.now() - buttonPressMs < 1500) return
    buttonPressMs = Date.now()
    startScan()
  }
  function refreshRecent() { if (!recentProc.running) recentProc.running = true }

  function scanArgs() {
    var a = ["bash", root.script, "-P", "-o", root.outputDir, "-r", root.resolution, "-l", root.ocrLanguage]
    if (root.sides === "front") a.push("-s")
    if (root.colorMode === "gray") a.push("-g")
    else if (root.colorMode === "bw") a.push("-b")
    a.push("--paper", root.paperSize, "--multifeed", root.multifeed, "--skip-blank", root.skipBlankOn ? "on" : "off")
    return a
  }

  function startScan() {
    if (busy || scanProc.running) return   // a cancelled scan may still be shutting down
    if (buttonProc.running) {             // never open the device while a sensor poll is in flight
      pendingScan = true
      buttonProc.signal(15)
      buttonKillTimer.restart()
      return
    }
    beginScan()
  }
  function beginScan() {
    pendingScan = false
    if (busy || scanProc.running) return
    phase = "scanning"; pageCount = 0; message = ""; phaseMs = Date.now()
    scanProc.command = scanArgs()
    scanProc.running = true
  }
  // Cancel asks the script to stop (it stops its own workers); if it hasn't exited
  // after a grace period, it is killed.
  function cancelScan() {
    if (!scanProc.running) return
    scanProc.signal(15)
    killTimer.restart()
  }
  Timer { id: killTimer; interval: 10000; onTriggered: if (scanProc.running) scanProc.signal(9) }
  // Backstop past the script's own one-hour deadline.
  Timer {
    interval: 65 * 60 * 1000
    running: scanProc.running
    onTriggered: { root.message = strings.t("timedOut"); root.cancelScan() }
  }
  // The recent list has its own limits in the script; this one stops a stuck refresh.
  Timer {
    interval: 60000
    running: recentProc.running
    onTriggered: { recentProc.signal(15); recentKillTimer.restart() }
  }
  Timer { id: recentKillTimer; interval: 5000; onTriggered: if (recentProc.running) recentProc.signal(9) }

  // Notifications and labels get plain text only: strip anything markup-shaped.
  function plain(s) { return String(s || "").replace(/[<>&]/g, "").slice(0, 200) }

  function handleLine(line) {
    line = String(line)
    if (line.indexOf("@status ") === 0) {
      var p = line.slice(8).trim()
      if (p === "scanning" || p === "processing" || p === "ocr") { phase = p; phaseMs = Date.now() }
    } else if (line.indexOf("@page ") === 0) {
      var n = parseInt(line.slice(6), 10)
      if (isFinite(n) && n >= 0 && n < 10000) pageCount = n
    } else if (line.indexOf("@saved ") === 0) {
      var rest = line.slice(7), tab = rest.indexOf("\t")
      var pages = parseInt(rest.slice(0, tab), 10)
      var path = rest.slice(tab + 1)
      if (tab > 0 && path.indexOf(root.outputDir + "/") === 0) {
        pageCount = isFinite(pages) ? pages : pageCount
        lastSaved = path
        phase = "saved"; phaseMs = Date.now()
        afterSaved(path)
      }
    } else if (line.indexOf("@error ") === 0) {
      var msg = plain(line.slice(7))
      if (msg === "Cancelled") { phase = "cancelled" } else { phase = "error"; message = msg }
      phaseMs = Date.now()
    }
  }

  function afterSaved(path) {
    refreshRecent()
    if (root.afterScan === "arranger" && root.hasArranger) Quickshell.execDetached(["pdfarranger", path])
    else if (root.afterScan !== "none") Quickshell.execDetached(["xdg-open", path])
    if (root.paperlessOn) enqueueUpload(path)
  }

  function enqueueUpload(path) {
    if (path.indexOf(root.outputDir + "/") !== 0) return
    uploadQueue = uploadQueue.concat([path])
    pumpUpload()
  }
  function pumpUpload() {
    if (uploadProc.running || uploadQueue.length === 0) return
    var path = uploadQueue[0]
    uploadQueue = uploadQueue.slice(1)
    uploadingPath = path
    uploadProc.command = [
      "env",
      "PAPERLESS_URL=" + root.paperlessUrl,
      "PAPERLESS_TOKEN_FILE=" + root.paperlessTokenFile,
      "SCAN_OUTPUT_DIR=" + root.outputDir,
      "UPLOAD_TAGS=" + root.paperlessTags,
      "UPLOAD_CORRESPONDENT=" + root.paperlessCorrespondent,
      "UPLOAD_DOCUMENT_TYPE=" + root.paperlessDocumentType,
      "AFTER_UPLOAD=" + (root.paperlessAutoDelete ? "delete" : root.paperlessAfterUpload),
      "PAPERLESS_AUTO_DELETE=" + (root.paperlessAutoDelete ? "On" : "Off"),
      "PAPERLESS_AUTO_CLEAR=" + (root.paperlessAutoClear ? "On" : "Off"),
      "PAPERLESS_CLEAR_RETENTION=" + root.paperlessClearRetention,
      "PAPERLESS_CLEAR_DUPLICATES=" + (root.paperlessClearDuplicates ? "On" : "Off"),
      "bash", root.uploader, "--file", path
    ]
    uploadProc.running = true
  }
  function notifyUpload(text) {
    Quickshell.execDetached(["notify-send", "-a", "ScanSnap + Paperless", "ScanSnap + Paperless", root.plain(text)])
  }

  function openFile(path) { Quickshell.execDetached(["xdg-open", path]) }
  function editFile(path) { Quickshell.execDetached(["pdfarranger", path]) }
  function openFolder() { Quickshell.execDetached(["xdg-open", root.outputDir]) }
  function copyPath(path) { Quickshell.execDetached(["wl-copy", "--", path]) }

  // Delete = move to the desktop Trash (recoverable), after the shell's own
  // confirmation dialog (the one Omarchy uses for deleting clipboard history).
  property string pendingDelete: ""
  function deleteClicked(path) { if (path.indexOf(root.outputDir + "/") === 0) pendingDelete = path }
  function cancelDelete() { pendingDelete = "" }
  function confirmDelete() {
    var path = pendingDelete
    pendingDelete = ""
    if (path === "" || trashProc.running) return
    if (lastSaved === path) lastSaved = ""
    trashProc.command = ["gio", "trash", "--", path]
    trashProc.running = true
  }
  onOpenedChanged: if (!opened) pendingDelete = ""
  Process {
    id: trashProc
    onExited: function(code) {
      if (code !== 0) Quickshell.execDetached(["notify-send", "-a", "ScanSnap + Paperless", "ScanSnap + Paperless", strings.t("deleteFailed")])
      root.refreshRecent()
    }
  }

  function baseName(path) { return String(path).replace(/^.*\//, "") }
  function sizeText(bytes) {
    var b = Number(bytes) || 0
    if (b >= 1048576) return Commons.I18n.formatNumber(Number((b / 1048576).toFixed(1))) + " MB"
    return Commons.I18n.formatNumber(Math.max(1, Math.round(b / 1024))) + " KB"
  }
  function ageText(sec) {
    var d = Math.max(0, Math.floor(nowMs / 1000 - sec))
    if (d < 60) return strings.t("justNow")
    if (d < 3600) return strings.tn("minutesAgo", Math.floor(d / 60)).arg(Math.floor(d / 60))
    if (d < 86400) return strings.tn("hoursAgo", Math.floor(d / 3600)).arg(Math.floor(d / 3600))
    var dt = new Date(sec * 1000), loc = Qt.locale(Commons.I18n.formatLocale)
    return dt.getFullYear() === new Date(nowMs).getFullYear()
      ? dt.toLocaleString(loc, "MMM d, h:mm ap") : dt.toLocaleDateString(loc, "MMM d, yyyy")
  }

  // ------------------------------------------------------------ processes
  // Which required tools are missing, and whether PDF Arranger is available.
  Process {
    id: toolsProc
    command: ["sh", "-c", "for t in scanimage magick tesseract; do command -v \"$t\" >/dev/null || echo \"missing $t\"; done; command -v pdfarranger >/dev/null && echo has-arranger; true"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var miss = [], lines = String(text || "").split("\n")
        root.hasArranger = false
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].indexOf("missing ") === 0) miss.push(lines[i].slice(8))
          else if (lines[i] === "has-arranger") root.hasArranger = true
        }
        root.missingTools = miss.join(", ")
      }
    }
  }

  // `scanimage -L` lines look like: device `fujitsu:ScanSnap S1500:66519' is a FUJITSU ScanSnap S1500 scanner
  Process {
    id: listProc
    command: ["scanimage", "-L"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var name = ""
        var device = ""
        var lines = String(text || "").split("\n")
        for (var i = 0; i < lines.length && i < 50; i++) {
          var m = lines[i].match(/^device `(fujitsu:[^']{1,120})'/)
          if (!m) continue
          device = m[1]
          var n = device.match(/^fujitsu:([^:]{1,64})/)
          name = n ? n[1] : ""
          break
        }
        if (device !== root.scannerDevice) root.scanButtonUnsupported = false
        root.scannerChecked = true
        if (device === "") root.markScannerGone()
        else {
          root.scannerDevice = device
          root.scannerName = name
        }
      }
    }
    onExited: function(code) {
      if (code !== 0) root.markScannerGone()
    }
  }

  Process {
    id: buttonProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.buttonLastResult = String(text || "").trim()
    }
    onExited: function(code) {
      buttonKillTimer.stop()
      var result = root.buttonLastResult
      if (root.pendingScan) { root.beginScan(); return }
      if (!root.scanButtonWatch) return
      if (result === "") result = code === 0 ? "" : "gone"
      root.handleScanButtonResult(result)
    }
  }
  Timer {
    id: buttonTimer
    interval: root.buttonPollMs
    running: root.scanButtonWatch && !root.pendingScan
    repeat: true
    onTriggered: root.pollScanButton()
  }
  Timer {
    id: buttonKillTimer
    interval: 8000
    onTriggered: if (buttonProc.running) buttonProc.signal(15)
  }
  Timer {
    interval: 15000
    running: root.scanButtonSeek
    repeat: true
    onTriggered: root.checkScanner()
  }
  onScanButtonWatchChanged: {
    if (scanButtonWatch) {
      buttonSeenIdle = false
      buttonLast = ""
      buttonFailCount = 0
      buttonPollMs = 1000
      Qt.callLater(root.pollScanButton)
    } else if (buttonProc.running && !pendingScan) {
      buttonProc.signal(15)
    }
  }

  Process {
    id: scanProc
    stdout: SplitParser { onRead: function(line) { root.handleLine(line) } }
    onExited: function(code) {
      killTimer.stop()   // armed for this run only: never let it reach the next scan
      if (root.busy) {
        root.phase = (code === 130 || code === 143 || code === 137) && root.message === "" ? "cancelled" : "error"
        if (root.phase === "error" && root.message === "") root.message = strings.t("failed")
        root.phaseMs = Date.now()
      }
      if (root.phase === "error" && !root.opened)
        Quickshell.execDetached(["notify-send", "-a", "ScanSnap + Paperless", "ScanSnap + Paperless", root.plain(root.message)])
      if (root.phase === "error") root.checkScanner()
    }
  }

  Process {
    id: uploadProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.lastUploadStatus = String(text || "").trim()
    }
    onExited: function(code) {
      var name = root.baseName(root.uploadingPath)
      var status = root.lastUploadStatus
      if (code === 0 && status.indexOf("archived-unconfirmed ") === 0)
        root.notifyUpload(strings.t("paperlessUnconfirmed").arg(name))
      else if (code === 0 && status.indexOf("deleted ") === 0)
        root.notifyUpload(strings.t("paperlessDeleted").arg(name))
      else if (code === 0) root.notifyUpload(strings.t("paperlessUploaded").arg(name))
      else if (code === 4) root.notifyUpload(strings.t("paperlessBusy").arg(name))
      else if (code === 1) root.notifyUpload(strings.t("paperlessConfig"))
      else root.notifyUpload(strings.t("paperlessFailed").arg(name))
      root.uploadingPath = ""
      root.lastUploadStatus = ""
      root.refreshRecent()
      root.pumpUpload()
    }
  }

  Process {
    id: clearProc
    onExited: root.refreshRecent()
  }

  Process {
    id: recentProc
    command: ["bash", root.script, "-R", String(root.recentCount), "-o", root.outputDir]
    onExited: recentKillTimer.stop()   // armed for this refresh only
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = [], lines = String(text || "").split("\n")
        for (var i = 0; i < lines.length && out.length < root.recentCount; i++) {
          var f = lines[i].split("\t")
          if (f.length !== 5 || f[4].indexOf(root.outputDir + "/") !== 0) continue
          out.push({
            mtime: parseInt(f[0], 10) || 0,
            size: parseInt(f[1], 10) || 0,
            pages: parseInt(f[2], 10) || 0,
            thumb: /^\/[^\n]*\.png$/.test(f[3]) ? f[3] : "",
            path: f[4]
          })
        }
        root.recent = out
      }
    }
  }

  Timer {
    interval: 30000
    running: root.opened || root.windowOpen
    repeat: true
    onTriggered: { root.nowMs = Date.now(); root.refreshRecent() }
  }
  // Settle "Saved" / "Scan failed" back to the ready line after a while.
  Timer {
    interval: 15000
    running: root.phase === "saved" || root.phase === "cancelled" || root.phase === "error"
    onTriggered: root.phase = "idle"
  }
  onOutputDirChanged: refreshRecent()
  Component.onCompleted: { checkScanner(); refreshRecent(); clearSent() }

  // ------------------------------------------------------------ view
  component Label: Text {
    textFormat: Text.PlainText
    color: root.fg
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: Style.font.body
  }

  component Section: Label {
    color: root.dim
    font.pixelSize: Style.font.caption
    font.letterSpacing: 1
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(520))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      implicitHeight: scanBody.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      blocked: root.pendingDelete !== ""
      Keys.onReturnPressed: if (!root.busy && root.pendingDelete === "") root.startScan()

      ScanView {
        id: scanBody
        width: parent.width
        host: root
        strings: strings
      }
    }
  }

  FloatingWindow {
    id: popoutWindow
    visible: root.windowOpen
    title: "ScanSnap + Paperless"
    color: "#1a1b26"
    implicitWidth: 552
    implicitHeight: 820
    minimumSize: Qt.size(500, 520)

    onVisibleChanged: if (!visible) root.windowOpen = false
    onClosed: root.closeWindow()

    Rectangle {
      anchors.fill: parent
      color: popoutWindow.color

      Item {
        id: titleBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Style.space(36)

        Label {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("title")
          color: root.dim
          font.pixelSize: Style.font.caption
          font.letterSpacing: 2
        }
        PanelActionButton {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰅖"
          tooltipText: strings.t("closeWindow")
          foreground: root.dim
          onClicked: root.closeWindow()
        }
        MouseArea {
          anchors.fill: parent
          anchors.rightMargin: Style.space(36)
          cursorShape: Qt.SizeAllCursor
          onPressed: popoutWindow.startSystemMove()
        }
      }

      Flickable {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: titleBar.bottom
        anchors.bottom: parent.bottom
        anchors.margins: Style.space(16)
        contentWidth: width
        contentHeight: windowBody.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScanView {
          id: windowBody
          width: parent.width
          host: root
          strings: strings
        }
      }

      Keys.onEscapePressed: root.closeWindow()
      focus: root.windowOpen
    }
  }
}
