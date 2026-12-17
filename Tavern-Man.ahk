; Tavern-Man — AutoHotkey v2 Configuration & Server Manager for SillyTavern
; Copyright (C) 2026 Fooly-Cooly
; SPDX-License-Identifier: GPL-3.0-or-later

#Requires AutoHotkey v2.0
#SingleInstance Force
;@Ahk2Exe-AddResource assets\tray_running.ico, 160

; ============================================================================
; 1. APPLICATION STATE & DEFINITIONS
; ============================================================================
global INI_FILE := A_ScriptDir "\Tavern-Man.ini"

global App := {
    STDir: IniRead(INI_FILE, "Manager", "STDir", ""),
    NodePath: IniRead(INI_FILE, "Manager", "NodePath", ""),
    AutoStart: Integer(IniRead(INI_FILE, "Manager", "AutoStart", 0)),
    MinToTray: Integer(IniRead(INI_FILE, "Manager", "MinToTray", 1)),
    StartupFlags: IniRead(INI_FILE, "Manager", "StartupFlags", ""),
    LaunchedPid: 0,
    EmbeddedHwnd: 0,
    IsSyncingFlags: false
}

; Maps GUI control names to config.yaml keys and defaults
global CONFIG_FIELDS := [
    {ctrl: "Port",                    key: "port",                     def: "8000",          type: "scalar"},
    {ctrl: "ListenIPv4",              key: "listenAddress.ipv4",       def: "0.0.0.0",       type: "scalar"},
    {ctrl: "ListenIPv6",              key: "listenAddress.ipv6",       def: "[::]",          type: "scalar"},
    {ctrl: "Listen",                  key: "listen",                   def: "false",         type: "bool"},
    {ctrl: "EnableForwardedWhitelist",key: "enableForwardedWhitelist", def: "false",         type: "bool"},
    {ctrl: "DnsPreferIPv6",           key: "dnsPreferIPv6",            def: "false",         type: "bool"},
    {ctrl: "WhitelistMode",           key: "whitelistMode",            def: "true",          type: "bool"},
    {ctrl: "BasicAuthMode",           key: "basicAuthMode",            def: "false",         type: "bool"},
    {ctrl: "BasicUser",               key: "basicAuthUser.username",   def: "user",          type: "scalar"},
    {ctrl: "BasicPass",               key: "basicAuthUser.password",   def: "password",      type: "scalar"},
    {ctrl: "EnableUserAccounts",      key: "enableUserAccounts",       def: "false",         type: "bool"},
    {ctrl: "EnableDiscreetLogin",     key: "enableDiscreetLogin",      def: "false",         type: "bool"},
    {ctrl: "PerUserBasicAuth",        key: "perUserBasicAuth",         def: "false",         type: "bool"},
    {ctrl: "SslEnabled",              key: "ssl.enabled",              def: "false",         type: "bool"},
    {ctrl: "SslCertPath",             key: "ssl.certPath",             def: "certs/cert.pem",type: "scalar"},
    {ctrl: "SslKeyPath",              key: "ssl.keyPath",              def: "certs/privkey.pem", type: "scalar"}
]

; Optional SillyTavern CLI startup flags (from src/command-line.js)
; [flagName, defaultArg, category, description]
global FLAG_LIBRARY := [
    ["--listen",                    "true",          "Network",  "Listen on all network interfaces (overrides listen)"],
    ["--port",                      "8000",          "Network",  "Override the server listening port"],
    ["--enableIPv4",                "true",          "Network",  "Enable IPv4 protocol (true, false, or auto)"],
    ["--enableIPv6",                "true",          "Network",  "Enable IPv6 protocol (true, false, or auto)"],
    ["--listenAddressIPv4",         "0.0.0.0",       "Network",  "Specific IPv4 address to listen on"],
    ["--listenAddressIPv6",         "[::]",          "Network",  "Specific IPv6 address to listen on"],
    ["--dnsPreferIPv6",             "true",          "Network",  "Prefer IPv6 for DNS resolution"],
    ["--whitelist",                 "true",          "Security", "Enable IP whitelist mode (overrides whitelistMode)"],
    ["--basicAuthMode",             "true",          "Security", "Enable HTTP Basic Authentication"],
    ["--disableCsrf",               "true",          "Security", "Disable CSRF protection (not recommended)"],
    ["--ssl",                       "true",          "SSL",      "Enable HTTPS/SSL mode"],
    ["--certPath",                  "certs/cert.pem","SSL",      "Path to SSL certificate file"],
    ["--keyPath",                   "certs/privkey.pem", "SSL",  "Path to SSL private key file"],
    ["--browserLaunchEnabled",      "true",          "Browser",  "Automatically open SillyTavern in browser on start"],
    ["--browserLaunchHostname",     "auto",          "Browser",  "Override browser launch hostname (auto, localhost, etc.)"],
    ["--browserLaunchPort",         "-1",            "Browser",  "Override browser launch port (-1 = server port)"],
    ["--browserLaunchAvoidLocalhost","true",         "Browser",  "Avoid 'localhost' when auto-opening browser"],
    ["--dataRoot",                  "./data",        "Paths",    "Override data root directory (standalone mode)"],
    ["--configPath",                "./config.yaml", "Paths",    "Override config.yaml path (standalone mode)"],
    ["--global",                    "",              "Paths",    "Use global user data/config paths instead of server dir"],
    ["--corsProxy",                 "true",          "Proxy",    "Enable built-in CORS proxy"],
    ["--requestProxyEnabled",       "true",          "Proxy",    "Enable outgoing request proxy"],
    ["--requestProxyUrl",           "http://127.0.0.1:8080", "Proxy", "Outgoing proxy URL (HTTP or SOCKS)"],
    ["--enableKeepAlive",           "true",          "Perf",     "Enable HTTP/HTTPS keep-alive globally"],
    ["--heartbeatInterval",         "30",            "Perf",     "Seconds between heartbeat file writes (0 = off)"]
]

; Layout constants shared between GUI construction and resize handling
global LAYOUT := {
    MarginX: 15,
    TopY: 48,
    ColW: 226,
    RightW: 451,
    BottomGap: 4,
    TabChromeW: 0,
    TabChromeH: 0
}

global MainGui := ""
global StatusBar := ""
global MainTabs := ""
global WhitelistBox := ""
global LVFlags := ""

; ============================================================================
; 2. STARTUP & INITIALIZATION
; ============================================================================
InitTrayMenu()
Persistent(App.MinToTray ? true : false)

; Auto-Start: launch server directly without opening the manager window.
; Pass any command-line argument to open the manager UI instead.
if (App.AutoStart && App.STDir != "" && A_Args.Length == 0) {
    if (LaunchServer(true))
        ExitApp()
}

BuildMainGui()
LoadConfigIntoGui()
SyncFlagListFromEdit()
UpdateServerUiState(false)
SetTimer(WatchServer, 1000)

; ============================================================================
; 3. TRAY & LIFECYCLE
; ============================================================================
InitTrayMenu() {
    if (!A_IsCompiled && FileExist(A_ScriptDir "\assets\icon.ico"))
        TraySetIcon(A_ScriptDir "\assets\icon.ico")
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Show / Hide Manager", ToggleTrayGui)
    A_TrayMenu.Add()
    A_TrayMenu.Add("Start Server", TrayStartServer)
    A_TrayMenu.Add("Stop Server", (*) => StopServer())
    A_TrayMenu.Add("Restart Server", TrayRestartServer)
    A_TrayMenu.Add()
    A_TrayMenu.Add("Exit", (*) => CleanExit())
    A_TrayMenu.Default := "Show / Hide Manager"
    A_IconTip := "Tavern-Man (Stopped)"
}

ToggleTrayGui(*) {
    global MainGui
    if (DllCall("IsWindowVisible", "Ptr", MainGui.Hwnd) && WinGetMinMax(MainGui.Hwnd) != -1)
        MainGui.Hide()
    else
        MainGui.Show()
}

TrayStartServer(*) {
    global App
    if (App.LaunchedPid && ProcessExist(App.LaunchedPid))
        return
    LaunchServer(false)
}

TrayRestartServer(*) {
    global App
    if (App.LaunchedPid && ProcessExist(App.LaunchedPid)) {
        ResetServerState()
        UpdateServerUiState(false)
    }
    LaunchServer(false)
}

DetectGuiClose(guiObj) {
    global App
    if (App.MinToTray) {
        guiObj.Hide()
        return 1
    }
    CleanExit()
}

CleanExit() {
    ResetServerState()
    ExitApp()
}

; ============================================================================
; 4. GUI CONSTRUCTION & RESIZING
; ============================================================================
BuildMainGui() {
    global App, LAYOUT, FLAG_LIBRARY
    global MainGui, StatusBar, MainTabs, WhitelistBox, LVFlags

    MainGui := Gui("+Resize -MaximizeBox", "Tavern-Man")
    MainGui.SetFont("s10", "Segoe UI")

    StatusBar := MainGui.Add("StatusBar", , " Status: Stopped")
    MainTabs := MainGui.Add("Tab3", "x14 y10 w717 h640 vMainTabs", ["Server Config", "Server Output", "Startup Flags", "Manager Settings"])
    MainTabs.GetPos(&tabX, &tabY)

    leftColX := tabX + LAYOUT.MarginX
    rightColX := leftColX + LAYOUT.ColW + 14
    gbPadTop := 28
    gbPadX := 14
    gbPadBot := 14
    rowH := 30
    col1Lbl := rightColX + gbPadX

    ; ---- TAB 1: SERVER CONFIG ----
    MainTabs.UseTab(1)

    ; Left column: IP Whitelist
    wlGB := MainGui.Add("GroupBox", "x" leftColX " y" LAYOUT.TopY " w" LAYOUT.ColW " h200 vWhitelistGB", "")
    chkWhitelist := MainGui.Add("Checkbox", "x" (leftColX + 10) " y" LAYOUT.TopY " w96 h20 vWhitelistMode", "IP Whitelist")
    WhitelistBox := MainGui.Add("ListBox", "x" leftColX " y" (LAYOUT.TopY + 20) " w" LAYOUT.ColW " h200 +0x100 vWhitelistBox")
    MainGui.Add("Edit", "x" leftColX " y+8 w" LAYOUT.ColW " h24 vWhitelistInput")
    ipBtnW := (LAYOUT.ColW - 8) // 2
    btnAddIP := MainGui.Add("Button", "x" leftColX " y+8 w" ipBtnW " h30 vBtnAddIP", "Add IP")
    btnRemoveIP := MainGui.Add("Button", "x+8 yp w" ipBtnW " h30 vBtnRemoveIP", "Remove")

    ; Right column: GroupBox 1 - Network & Listener
    netGB := MainGui.Add("GroupBox", "x" rightColX " y" LAYOUT.TopY " w" LAYOUT.RightW " h100", "Network && Listener")
    netGB.GetPos(, &ngY)

    r1 := ngY + gbPadTop
    r2 := r1 + rowH
    r3 := r2 + rowH

    r1TotalW := 38 + 4 + 48 + 4 + 46 + 4 + 46 + 4 + 48 + 10 + 2 + 10 + 34 + 4 + 64
    r1StartX := rightColX + (LAYOUT.RightW - r1TotalW) // 2
    MainGui.Add("Text", "x" r1StartX " y" r1 " w38 h20 +0x200", "Mode:")
    radAuto := MainGui.Add("Radio", "x+4 y" (r1 + 1) " w48 h20 Group vProtoAuto", "Auto")
    radIPv4 := MainGui.Add("Radio", "x+4 yp w46 h20 vProtoIPv4Only", "IPv4")
    radIPv6 := MainGui.Add("Radio", "x+4 yp w46 h20 vProtoIPv6Only", "IPv6")
    radBoth := MainGui.Add("Radio", "x+4 yp w48 h20 vProtoBoth", "Both")
    MainGui.Add("Text", "x+10 y" (r1 + 2) " w2 h18 +0x11")
    MainGui.Add("Text", "x+10 y" r1 " w34 h20 +Right +0x200", "Port:")
    MainGui.Add("Edit", "x+4 y" r1 " w64 h22 vPort")

    cbW1 := 142, cbW2 := 134, cbW3 := 108, cbGap := 16
    cbStartX := rightColX + (LAYOUT.RightW - (cbW1 + cbW2 + cbW3 + cbGap * 2)) // 2
    chkListen := MainGui.Add("Checkbox", "x" cbStartX " y" (r2 + 1) " w" cbW1 " h20 vListen", "Allow Remote (listen)")
    MainGui.Add("Checkbox", "x+" cbGap " yp w" cbW2 " h20 vEnableForwardedWhitelist", "Forwarded Whitelist")
    MainGui.Add("Checkbox", "x+" cbGap " yp w" cbW3 " h20 vDnsPreferIPv6", "DNS Prefer IPv6")

    MainGui.Add("Text", "x" col1Lbl " y" r3 " w40 h20 +0x200", "Listen:")
    MainGui.Add("Text", "x+4 y" r3 " w28 h20 +Right +0x200", "IPv4")
    MainGui.Add("Edit", "x+4 y" r3 " w150 h22 vListenIPv4")
    MainGui.Add("Text", "x+14 y" r3 " w28 h20 +Right +0x200", "IPv6")
    MainGui.Add("Edit", "x+4 y" r3 " w150 h22 vListenIPv6")

    netGB_H := (r3 + 22 - ngY) + gbPadBot
    netGB.Move(,,, netGB_H)

    ; Right column: GroupBox 2 - Security & Auth
    secGB := MainGui.Add("GroupBox", "x" rightColX " y" (ngY + netGB_H + 12) " w" LAYOUT.RightW " h100", "Security && Authentication")
    secGB.GetPos(, &sgY)

    sr1 := sgY + gbPadTop
    sr2 := sr1 + rowH

    MainGui.Add("Text", "x" col1Lbl " y" sr1 " w70 h20 +0x200", "Basic User:")
    MainGui.Add("Edit", "x+6 y" sr1 " w130 h22 vBasicUser")
    MainGui.Add("Text", "x+14 y" sr1 " w70 h20 +0x200", "Basic Pass:")
    MainGui.Add("Edit", "x+6 y" sr1 " w126 h22 +Password vBasicPass")

    scW1 := 82, scW2 := 82, scW3 := 102, scW4 := 98, scGap := 18
    scStartX := rightColX + (LAYOUT.RightW - (scW1 + scW2 + scW3 + scW4 + scGap * 3)) // 2
    MainGui.Add("Checkbox", "x" scStartX " y" (sr2 + 1) " w" scW1 " h20 vBasicAuthMode", "Basic Auth")
    MainGui.Add("Checkbox", "x+" scGap " yp w" scW2 " h20 vEnableUserAccounts", "Multi-User")
    MainGui.Add("Checkbox", "x+" scGap " yp w" scW3 " h20 vEnableDiscreetLogin", "Discreet Login")
    MainGui.Add("Checkbox", "x+" scGap " yp w" scW4 " h20 vPerUserBasicAuth", "Per-User Auth")

    secGB_H := (sr2 + 22 - sgY) + gbPadBot
    secGB.Move(,,, secGB_H)

    ; Right column: GroupBox 3 - Browser & SSL
    bsGB := MainGui.Add("GroupBox", "x" rightColX " y" (sgY + secGB_H + 12) " w" LAYOUT.RightW " h100", "Browser && SSL")
    bsGB.GetPos(, &bgY)

    br1 := bgY + gbPadTop
    br2 := br1 + rowH
    br3 := br2 + rowH

    br1TotalW := 82 + 10 + 2 + 10 + 132 + 6 + 96
    br1StartX := rightColX + (LAYOUT.RightW - br1TotalW) // 2
    chkSsl := MainGui.Add("Checkbox", "x" br1StartX " y" (br1 + 1) " w82 h20 vSslEnabled", "Enable SSL")
    MainGui.Add("Text", "x+10 y" (br1 + 2) " w2 h18 +0x11")
    MainGui.Add("Text", "x+10 y" br1 " w132 h22 +0x200", "Auto-Open in Browser:")
    MainGui.Add("DropDownList", "x+6 y" br1 " w96 vBrowser", ["disabled", "default", "chrome", "firefox", "edge"])

    MainGui.Add("Text", "x" col1Lbl " y" br2 " w96 h20 +0x200", "SSL Certificate:")
    MainGui.Add("Edit", "x+4 y" br2 " w245 h22 vSslCertPath")
    btnBrowseCert := MainGui.Add("Button", "x+8 y" (br2 - 1) " w70 h24 vBtnBrowseCert", "Browse")

    MainGui.Add("Text", "x" col1Lbl " y" br3 " w96 h20 +0x200", "SSL Key:")
    MainGui.Add("Edit", "x+4 y" br3 " w245 h22 vSslKeyPath")
    btnBrowseKey := MainGui.Add("Button", "x+8 y" (br3 - 1) " w70 h24 vBtnBrowseKey", "Browse")

    bsGB_H := (br3 + 22 - bgY) + gbPadBot
    bsGB.Move(,,, bsGB_H)

    ; Startup CLI Flags edit
    flagsY := bgY + bsGB_H + 12
    MainGui.Add("Text", "x" rightColX " y" flagsY " w" LAYOUT.RightW, "Enabled Startup Flags (CLI Overrides):")
    flagsEdit := MainGui.Add("Edit", "x" rightColX " y+6 w" LAYOUT.RightW " r3 vStartupFlags", App.StartupFlags)

    ; Action buttons
    actW := 145, actGap := 8
    actX := rightColX + (LAYOUT.RightW - (actW * 3 + actGap * 2)) // 2
    btnSave := MainGui.Add("Button", "x" actX " y+14 w" actW " h30 vBtnSave", "Save Config")
    btnCopyCLI := MainGui.Add("Button", "x+" actGap " yp w" actW " h30 vBtnCopyCLI", "Copy Command")
    btnToggleServer := MainGui.Add("Button", "x+" actGap " yp w" actW " h30 Default vBtnToggleServer", "Launch Server")
    btnSave.GetPos(, &bsY,, &bsH)

    targetBottomY := bsY + bsH
    AlignLeftColumn()

    ; ---- TAB 2: SERVER OUTPUT ----
    MainTabs.UseTab(2)
    tabContentW := (rightColX + LAYOUT.RightW) - leftColX
    consoleTopY := 77
    consoleH := targetBottomY - consoleTopY

    MainGui.Add("GroupBox", "x" leftColX " y48 w" tabContentW " h" (targetBottomY - 48) " vConsoleGB", "Live Server Console Stream")
    tabBtnW := 100, tabBtnGap := 8
    tabBtnStartX := (rightColX + LAYOUT.RightW) - (tabBtnW * 3 + tabBtnGap * 2) - 10
    btnTabStart := MainGui.Add("Button", "x" tabBtnStartX " y42 w" tabBtnW " h28 vBtnTabStart", "Start Server")
    btnTabStop := MainGui.Add("Button", "x+" tabBtnGap " yp w" tabBtnW " h28 vBtnTabStop", "Stop Server")
    btnTabRestart := MainGui.Add("Button", "x+" tabBtnGap " yp w" tabBtnW " h28 vBtnTabRestart", "Restart Server")

    MainGui.Add("Progress", "x" leftColX " y" consoleTopY " w" tabContentW " h" consoleH " +Background000000 -Smooth vConsoleBg", 0)
    consolePanel := MainGui.Add("Text", "x" leftColX " y" (consoleTopY + (consoleH // 2) - 32) " w" tabContentW " h64 +BackgroundTrans +Center vConsolePanel", "[ Server Offline ]`n`nClick 'Start Server' above or 'Launch Server' on Server Config.")
    consolePanel.SetFont("cAAAAAA s11", "Segoe UI")

    ; ---- TAB 3: STARTUP FLAGS ----
    MainTabs.UseTab(3)
    MainGui.Add("GroupBox", "x" leftColX " y48 w" tabContentW " h" (targetBottomY - 48) " vFlagsGB", "Optional Startup Flags (check or double-click to toggle)")
    LVFlags := MainGui.Add("ListView", "x" leftColX " y" consoleTopY " w" tabContentW " h" consoleH " vLVFlags Grid -Multi +Checked", ["Flag", "Default", "Category", "Description"])
    for row in FLAG_LIBRARY
        LVFlags.Add(, row[1], row[2], row[3], row[4])
    Loop 3
        LVFlags.ModifyCol(A_Index, "AutoHdr")
    usedW := 0
    Loop 3
        usedW += SendMessage(0x101D, A_Index - 1, 0, LVFlags.Hwnd)
    LVFlags.ModifyCol(4, Max(120, tabContentW - usedW - 22))

    ; ---- TAB 4: MANAGER SETTINGS ----
    MainTabs.UseTab(4)
    msPadX := 14, msPadTop := 28, msPadBot := 14, msBtnW := 104, msGap := 8
    msInX := leftColX + msPadX
    msFullW := tabContentW - (msPadX * 2)
    stEditW := msFullW - msBtnW - msGap
    nodeEditW := msFullW - (msBtnW * 2) - (msGap * 2)

    dirGB := MainGui.Add("GroupBox", "x" leftColX " y48 w" tabContentW " h160", "Paths")
    dirGB.GetPos(, &dgY)

    MainGui.Add("Text", "x" msInX " y" (dgY + msPadTop) " w" msFullW, "SillyTavern Directory (containing server.js):")
    MainGui.Add("Edit", "x" msInX " y+6 w" stEditW " h22 ReadOnly vEditSTDir", App.STDir)
    btnBrowseST := MainGui.Add("Button", "x+" msGap " yp-1 w" msBtnW " h24", "Browse...")

    MainGui.Add("Text", "x" msInX " y+14 w" msFullW, "Node.exe Path (optional, uses PATH if blank):")
    nodeDisplay := (App.NodePath != "") ? App.NodePath : "(Default: node.exe on PATH)"
    MainGui.Add("Edit", "x" msInX " y+6 w" nodeEditW " h22 ReadOnly vEditNodePath", nodeDisplay)
    btnBrowseNode := MainGui.Add("Button", "x+" msGap " yp-1 w" msBtnW " h24", "Browse...")
    btnResetNode := MainGui.Add("Button", "x+" msGap " yp w" msBtnW " h24 vBtnResetNode", "Use PATH")
    btnResetNode.Enabled := (App.NodePath != "")
    btnResetNode.GetPos(, &rnY,, &rnH)

    dirGB_H := (rnY + rnH - dgY) + msPadBot
    dirGB.Move(,,, dirGB_H)

    behGB := MainGui.Add("GroupBox", "x" leftColX " y" (dgY + dirGB_H + 12) " w" tabContentW " h90", "Behavior")
    behGB.GetPos(, &bhY)

    checkBoot := MainGui.Add("Checkbox", "x" msInX " y" (bhY + msPadTop) " w150 h20", "Start with Windows")
    checkBoot.Value := IsStartWithWindowsEnabled() ? 1 : 0
    checkAuto := MainGui.Add("Checkbox", "x+28 yp w170 h20", "Start Server on Launch")
    checkAuto.Value := App.AutoStart
    checkTray := MainGui.Add("Checkbox", "x+28 yp w130 h20", "Minimize to Tray")
    checkTray.Value := App.MinToTray
    checkBoot.GetPos(, &caY,, &caH)

    behGB_H := (caY + caH - bhY) + msPadBot
    behGB.Move(,,, behGB_H)

    MainTabs.UseTab()

    ; Event bindings
    MainTabs.OnEvent("Change", OnTabChange)
    radAuto.OnEvent("Click", SyncNetworkControlStates)
    radIPv4.OnEvent("Click", SyncNetworkControlStates)
    radIPv6.OnEvent("Click", SyncNetworkControlStates)
    radBoth.OnEvent("Click", SyncNetworkControlStates)
    chkListen.OnEvent("Click", SyncNetworkControlStates)
    chkWhitelist.OnEvent("Click", SyncWhitelistControlStates)
    chkSsl.OnEvent("Click", SyncSslControlStates)
    btnBrowseCert.OnEvent("Click", (*) => SelectSslFile("SslCertPath", "Select SSL Certificate", "Certificates (*.pem; *.crt; *.cer)"))
    btnBrowseKey.OnEvent("Click", (*) => SelectSslFile("SslKeyPath", "Select SSL Private Key", "Private Keys (*.key; *.pem)"))
    btnAddIP.OnEvent("Click", AddWhitelistIP)
    btnRemoveIP.OnEvent("Click", RemoveWhitelistIP)
    btnSave.OnEvent("Click", SaveAllConfig)
    btnCopyCLI.OnEvent("Click", CopyCommandLine)
    btnToggleServer.OnEvent("Click", ToggleServerState)
    btnTabStart.OnEvent("Click", (*) => LaunchServer(false))
    btnTabStop.OnEvent("Click", (*) => StopServer())
    btnTabRestart.OnEvent("Click", TrayRestartServer)
    flagsEdit.OnEvent("LoseFocus", (*) => SyncFlagListFromEdit())
    LVFlags.OnEvent("ItemCheck", OnFlagItemCheck)
    LVFlags.OnEvent("DoubleClick", OnFlagDoubleClick)
    btnBrowseST.OnEvent("Click", SelectSTFolder)
    btnBrowseNode.OnEvent("Click", SelectNodeExe)
    btnResetNode.OnEvent("Click", ResetNodePath)
    checkAuto.OnEvent("Click", OnToggleAutoStart)
    checkTray.OnEvent("Click", OnToggleMinToTray)
    checkBoot.OnEvent("Click", OnToggleStartWithWindows)
    MainGui.OnEvent("Close", DetectGuiClose)
    MainGui.OnEvent("Size", OnSize)
    OnMessage(0x0200, OnMouseMove)

    ; Fit window tightly around tab chrome
    StatusBar.GetPos(,,, &sbH)
    contentW := (rightColX + LAYOUT.RightW + LAYOUT.MarginX + 2) - tabX
    contentH := (targetBottomY + 10) - tabY
    MainTabs.Move(,, contentW, contentH)

    LAYOUT.TabChromeW := (tabX * 2) - 2
    LAYOUT.TabChromeH := sbH + LAYOUT.BottomGap
    guiW := contentW + LAYOUT.TabChromeW
    guiH := tabY + contentH + LAYOUT.TabChromeH

    MainGui.Opt("+MinSize" guiW "x" guiH " +MaxSize" guiW "x")
    MainGui.Show("w" guiW " h" guiH)
    WinWait("Tavern-Man")
    btnToggleServer.Focus()
}

AlignLeftColumn() {
    global MainGui, LAYOUT
    MainGui["BtnSave"].GetPos(, &saveY,, &saveH)
    MainGui["StartupFlags"].GetPos(, &flagsY,, &flagsH)
    MainGui["WhitelistGB"].GetPos(, &wlY)
    MainGui["WhitelistBox"].GetPos(, &lbY)
    MainGui["WhitelistInput"].GetPos(,,, &inpH)

    MainGui["BtnAddIP"].Move(, saveY,, saveH)
    MainGui["BtnRemoveIP"].Move(, saveY,, saveH)
    inpY := (flagsY + flagsH) - inpH
    MainGui["WhitelistInput"].Move(, inpY)
    MainGui["WhitelistBox"].Move(,, LAYOUT.ColW, inpY - 8 - lbY)
    MainGui["WhitelistGB"].Move(,, LAYOUT.ColW, (inpY - 8) - wlY)
}

OnSize(guiObj, minMax, *) {
    global App, MainGui, LAYOUT
    if (minMax == -1 && App.MinToTray) {
        guiObj.Hide()
        return
    }

    try MainGui.GetClientPos(,, &guiW, &guiH)
    if (!IsSet(guiW) || !IsSet(guiH))
        return

    MainGui["MainTabs"].Move(,, guiW - LAYOUT.TabChromeW, guiH - LAYOUT.TabChromeH)
    AlignLeftColumn()

    boxW := guiW - LAYOUT.TabChromeW - (LAYOUT.MarginX * 2) - 2
    gbH := (guiH - LAYOUT.TabChromeH - 10) - 48
    consoleH := (guiH - LAYOUT.TabChromeH - 10) - 77
    MainGui["ConsoleGB"].Move(,, boxW, gbH)
    MainGui["ConsoleBg"].Move(,, boxW, consoleH)
    MainGui["ConsolePanel"].Move(, 77 + (consoleH // 2) - 32, boxW, 64)
    MainGui["FlagsGB"].Move(,, boxW, gbH)
    MainGui["LVFlags"].Move(,, boxW, consoleH)

    DetectHiddenWindows(true)
    if (App.EmbeddedHwnd && WinExist("ahk_id " App.EmbeddedHwnd))
        FitEmbeddedConsole()
}

OnTabChange(ctrl, *) {
    global App
    DetectHiddenWindows(true)
    if (!App.EmbeddedHwnd || !WinExist("ahk_id " App.EmbeddedHwnd))
        return
    if (ctrl.Value == 2) {
        WinShow("ahk_id " App.EmbeddedHwnd)
        FitEmbeddedConsole()
    } else {
        WinHide("ahk_id " App.EmbeddedHwnd)
    }
}

; ============================================================================
; 5. MANAGER SETTINGS & WHITELIST HANDLERS
; ============================================================================
ResolveConfigPath() {
    global App
    if (App.STDir == "")
        return ""
    base := RTrim(App.STDir, "\")
    return base "\config.yaml"
}

ResolveNodePath() {
    global App
    return (App.NodePath != "") ? App.NodePath : "node.exe"
}

SelectSTFolder(*) {
    global App, INI_FILE, MainGui
    selected := FileSelect("D", App.STDir, "Select your SillyTavern folder (containing server.js)")
    if (selected == "") {
        TrimWorkingSet()
        return
    }

    App.STDir := selected
    MainGui["EditSTDir"].Value := App.STDir
    IniWrite(App.STDir, INI_FILE, "Manager", "STDir")

    if (!FileExist(RTrim(App.STDir, "\") "\server.js"))
        MsgBox("Note: server.js was not found in:`n" App.STDir "`n`nVerify the folder (often the 'sillytavern' subfolder) before launching.", "server.js Not Found", 48)

    LoadConfigIntoGui()
    UpdateServerUiState(App.LaunchedPid && ProcessExist(App.LaunchedPid))
    TrimWorkingSet()
}

SelectNodeExe(*) {
    global App, INI_FILE, MainGui
    selected := FileSelect(3, App.NodePath, "Select node.exe", "Executables (*.exe)")
    if (selected == "") {
        TrimWorkingSet()
        return
    }

    App.NodePath := selected
    MainGui["EditNodePath"].Value := App.NodePath
    MainGui["BtnResetNode"].Enabled := true
    IniWrite(App.NodePath, INI_FILE, "Manager", "NodePath")
    TrimWorkingSet()
}

; Releases Shell IFileDialog pages loaded into the working set by FileSelect
TrimWorkingSet() {
    DllCall("SetProcessWorkingSetSize", "Ptr", DllCall("GetCurrentProcess", "Ptr"), "Ptr", -1, "Ptr", -1)
}

ResetNodePath(*) {
    global App, INI_FILE, MainGui
    App.NodePath := ""
    MainGui["EditNodePath"].Value := "(Default: node.exe on PATH)"
    MainGui["BtnResetNode"].Enabled := false
    IniDelete(INI_FILE, "Manager", "NodePath")
}

SelectSslFile(ctrlName, title, filter) {
    global App, MainGui
    selected := FileSelect(3, App.STDir, title, filter)
    if (selected != "")
        MainGui[ctrlName].Value := selected
    TrimWorkingSet()
}

OnToggleAutoStart(ctrl, *) {
    global App, INI_FILE
    App.AutoStart := ctrl.Value
    IniWrite(App.AutoStart, INI_FILE, "Manager", "AutoStart")
}

OnToggleMinToTray(ctrl, *) {
    global App, INI_FILE
    App.MinToTray := ctrl.Value
    IniWrite(App.MinToTray, INI_FILE, "Manager", "MinToTray")
    Persistent(App.MinToTray ? true : false)
}

IsStartWithWindowsEnabled() {
    try
        return RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Run", "Tavern-Man") != ""
    catch
        return false
}

OnToggleStartWithWindows(ctrl, *) {
    regKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
    valName := "Tavern-Man"
    if (ctrl.Value) {
        cmd := A_IsCompiled
            ? '"' A_ScriptFullPath '"'
            : '"' A_AhkPath '" "' A_ScriptFullPath '"'
        try
            RegWrite(cmd, "REG_SZ", regKey, valName)
        catch as err {
            ctrl.Value := 0
            MsgBox("Failed to enable Start with Windows:`n" err.Message, "Registry Error", 16)
        }
    } else {
        try
            RegDelete(regKey, valName)
        catch as err {
            ctrl.Value := 1
            MsgBox("Failed to disable Start with Windows:`n" err.Message, "Registry Error", 16)
        }
    }
}

AddWhitelistIP(*) {
    global MainGui, WhitelistBox
    ip := Trim(MainGui["WhitelistInput"].Value)
    if (ip == "") {
        MsgBox("Enter an IP address or CIDR range (e.g., 192.168.1.0/24).", "Input Required", 48)
        return
    }
    if (RegExMatch(ip, "[\r\n]")) {
        MsgBox("IP entry cannot contain line breaks.", "Invalid Input", 48)
        return
    }

    for existing in ControlGetItems(WhitelistBox) {
        if (existing == ip) {
            MsgBox("'" ip "' is already in the whitelist.", "Duplicate Entry", 64)
            return
        }
    }

    WhitelistBox.Add([ip])
    MainGui["WhitelistInput"].Value := ""
}

RemoveWhitelistIP(*) {
    global WhitelistBox
    idx := WhitelistBox.Value
    if (!idx)
        return
    WhitelistBox.Delete(idx)
}

; ============================================================================
; 6. YAML CONFIG READER & NON-DESTRUCTIVE WRITER
; ============================================================================
ParseYamlScalar(raw) {
    val := SplitYamlComment(raw).value
    if (val == "")
        return ""

    len := StrLen(val)
    if (len >= 2) {
        first := SubStr(val, 1, 1), last := SubStr(val, len, 1)
        if ((first == '"' && last == '"') || (first == "'" && last == "'"))
            return SubStr(val, 2, len - 2)
    }
    return val
}

SplitYamlComment(raw) {
    inSingle := false
    inDouble := false
    Loop Parse, raw {
        ch := A_LoopField
        if (ch == "'" && !inDouble)
            inSingle := !inSingle
        else if (ch == '"' && !inSingle)
            inDouble := !inDouble
        else if (ch == "#" && !inSingle && !inDouble) {
            if (A_Index == 1 || RegExMatch(SubStr(raw, A_Index - 1, 1), "\s"))
                return {value: Trim(SubStr(raw, 1, A_Index - 1)), comment: " " SubStr(raw, A_Index)}
        }
    }
    return {value: Trim(raw), comment: ""}
}

FormatYamlScalar(val, origRaw := "") {
    suffix := (origRaw != "") ? SplitYamlComment(origRaw).comment : ""
    s := String(val)

    if (s == "")
        return '""' suffix
    if (s == "true" || s == "false" || RegExMatch(s, "^-?\d+$"))
        return s suffix

    if (RegExMatch(s, '[:#\[\]{}"' "'" ']|^\s|\s$|^[*&!@`\-?]')) {
        escaped := StrReplace(StrReplace(s, "\", "\\"), '"', '\"')
        return '"' escaped '"' suffix
    }
    return s suffix
}

ReadServerConfig(yamlPath) {
    global CONFIG_FIELDS
    cfg := Map()
    for f in CONFIG_FIELDS
        cfg[f.key] := f.def
    cfg["protocol.ipv4"] := "true"
    cfg["protocol.ipv6"] := "false"
    cfg["browserLaunch.enabled"] := "false"
    cfg["browserLaunch.browser"] := "default"
    cfg["whitelist"] := []

    if (yamlPath == "" || !FileExist(yamlPath))
        return cfg

    try
        content := FileRead(yamlPath, "UTF-8")
    catch as err
        throw Error("Failed to read config.yaml: " err.Message)

    section := ""
    sectionIndent := -1

    Loop Parse, content, "`n", "`r" {
        line := A_LoopField
        trimmed := Trim(line)
        if (trimmed == "" || SubStr(trimmed, 1, 1) == "#")
            continue

        RegExMatch(line, "^(\s*)", &mIndent)
        indent := StrLen(mIndent[1])

        if (indent == 0) {
            section := ""
            sectionIndent := -1
            if (RegExMatch(line, "^([A-Za-z0-9_]+)\s*:(.*)$", &mTop)) {
                key := mTop[1], rest := Trim(mTop[2])
                if (rest == "" || SubStr(rest, 1, 1) == "#") {
                    section := key
                } else if (key == "whitelist" && ParseYamlScalar(rest) == "[]") {
                    cfg["whitelist"] := []
                } else if (cfg.Has(key)) {
                    cfg[key] := ParseYamlScalar(rest)
                }
            }
            continue
        }

        if (section == "whitelist") {
            if (RegExMatch(line, "^\s*-\s*(.+)$", &mItem))
                cfg["whitelist"].Push(ParseYamlScalar(mItem[1]))
            continue
        }

        if (section != "") {
            if (sectionIndent == -1)
                sectionIndent := indent
            if (indent == sectionIndent && RegExMatch(line, "^\s+([A-Za-z0-9_]+)\s*:(.*)$", &mSub)) {
                fullKey := section "." mSub[1]
                if (cfg.Has(fullKey))
                    cfg[fullKey] := ParseYamlScalar(mSub[2])
            }
        }
    }

    return cfg
}

WriteServerConfig(yamlPath, cfg) {
    if (!FileExist(yamlPath)) {
        defaultYaml := RegExReplace(yamlPath, "\\config\.yaml$", "\default\config.yaml")
        if (FileExist(defaultYaml))
            FileCopy(defaultYaml, yamlPath, false)
        else
            FileAppend("", yamlPath, "UTF-8-RAW")
    }

    try
        content := FileRead(yamlPath, "UTF-8")
    catch as err
        throw Error("Failed to read config.yaml for update: " err.Message)

    lines := StrSplit(content, "`n", "`r")
    outLines := []
    writtenKeys := Map()

    section := ""
    sectionIndent := -1
    inWhitelist := false

    for line in lines {
        trimmed := Trim(line)
        if (trimmed == "" || SubStr(trimmed, 1, 1) == "#") {
            outLines.Push(line)
            continue
        }

        RegExMatch(line, "^(\s*)", &mIndent)
        indent := StrLen(mIndent[1])

        if (inWhitelist) {
            if (indent > 0 && RegExMatch(line, "^\s*-\s*"))
                continue
            inWhitelist := false
        }

        if (indent == 0) {
            section := ""
            sectionIndent := -1
            if (RegExMatch(line, "^([A-Za-z0-9_]+)\s*:(.*)$", &mTop)) {
                key := mTop[1], rest := mTop[2]
                if (key == "whitelist") {
                    EmitWhitelistBlock(outLines, cfg["whitelist"])
                    writtenKeys["whitelist"] := true
                    if (Trim(rest) == "" || SubStr(Trim(rest), 1, 1) == "#")
                        inWhitelist := true
                    continue
                }
                if (Trim(rest) == "" || SubStr(Trim(rest), 1, 1) == "#") {
                    section := key
                    outLines.Push(line)
                    continue
                }
                if (cfg.Has(key)) {
                    outLines.Push(key ": " FormatYamlScalar(cfg[key], rest))
                    writtenKeys[key] := true
                    continue
                }
            }
            outLines.Push(line)
            continue
        }

        if (section != "") {
            if (sectionIndent == -1)
                sectionIndent := indent
            if (indent == sectionIndent && RegExMatch(line, "^(\s+)([A-Za-z0-9_]+)\s*:(.*)$", &mSub)) {
                fullKey := section "." mSub[2]
                if (cfg.Has(fullKey)) {
                    outLines.Push(mSub[1] mSub[2] ": " FormatYamlScalar(cfg[fullKey], mSub[3]))
                    writtenKeys[fullKey] := true
                    continue
                }
            }
        }
        outLines.Push(line)
    }

    ; Append any top-level keys that were missing from config.yaml
    for key, val in cfg {
        if (key == "whitelist") {
            if (!writtenKeys.Has("whitelist"))
                EmitWhitelistBlock(outLines, val)
            continue
        }
        if (!InStr(key, ".") && !writtenKeys.Has(key))
            outLines.Push(key ": " FormatYamlScalar(val))
    }

    newContent := ""
    for i, l in outLines
        newContent .= (i > 1 ? "`n" : "") l

    try {
        f := FileOpen(yamlPath, "w", "UTF-8-RAW")
        f.Write(newContent)
        f.Close()
    } catch as err {
        throw Error("Failed to write config.yaml: " err.Message)
    }
}

EmitWhitelistBlock(outLines, items) {
    if (items.Length == 0) {
        outLines.Push("whitelist: []")
        return
    }
    outLines.Push("whitelist:")
    for item in items
        outLines.Push("  - " FormatYamlScalar(item))
}

; ============================================================================
; 7. CONFIG <-> GUI SYNC
; ============================================================================
LoadConfigIntoGui(notify := false) {
    global MainGui, WhitelistBox, CONFIG_FIELDS

    cfgPath := ResolveConfigPath()
    try {
        cfg := ReadServerConfig(cfgPath)
    } catch as err {
        MsgBox(err.Message, "Config Read Error", 16)
        return
    }

    for f in CONFIG_FIELDS {
        ctrl := MainGui[f.ctrl]
        val := cfg[f.key]
        switch f.type {
            case "bool":
                ctrl.Value := (val == "true" || val == "1" || val == 1) ? 1 : 0
            case "list":
                try
                    ctrl.Choose(val)
                catch
                    ctrl.Choose(1)
            default:
                ctrl.Value := val
        }
    }

    isAuto := (cfg["protocol.ipv4"] == "auto" && cfg["protocol.ipv6"] == "auto")
    useV4 := (cfg["protocol.ipv4"] != "false")
    useV6 := (cfg["protocol.ipv6"] != "false")
    MainGui["ProtoAuto"].Value := isAuto ? 1 : 0
    MainGui["ProtoBoth"].Value := (!isAuto && useV4 && useV6) ? 1 : 0
    MainGui["ProtoIPv6Only"].Value := (!isAuto && !useV4 && useV6) ? 1 : 0
    MainGui["ProtoIPv4Only"].Value := (!isAuto && useV4 && !useV6) ? 1 : 0

    if (cfg["browserLaunch.enabled"] != "true") {
        MainGui["Browser"].Choose("disabled")
    } else {
        try
            MainGui["Browser"].Choose(cfg["browserLaunch.browser"])
        catch
            MainGui["Browser"].Choose("default")
    }

    SyncNetworkControlStates()
    SyncWhitelistControlStates()
    SyncSslControlStates()

    WhitelistBox.Delete()
    if (cfg["whitelist"].Length > 0)
        WhitelistBox.Add(cfg["whitelist"])

    if (notify)
        ShowShortTooltip("Reloaded config.yaml")
}

SyncNetworkControlStates(*) {
    global MainGui
    isListen := MainGui["Listen"].Value ? true : false
    isAuto := MainGui["ProtoAuto"].Value ? true : false
    useV4 := (isAuto || MainGui["ProtoIPv4Only"].Value || MainGui["ProtoBoth"].Value) ? true : false
    useV6 := (isAuto || MainGui["ProtoIPv6Only"].Value || MainGui["ProtoBoth"].Value) ? true : false
    MainGui["ListenIPv4"].Enabled := isListen && useV4
    MainGui["ListenIPv6"].Enabled := isListen && useV6
}

SyncSslControlStates(*) {
    global MainGui
    isSsl := MainGui["SslEnabled"].Value ? true : false
    MainGui["SslCertPath"].Enabled := isSsl
    MainGui["BtnBrowseCert"].Enabled := isSsl
    MainGui["SslKeyPath"].Enabled := isSsl
    MainGui["BtnBrowseKey"].Enabled := isSsl
}

SyncWhitelistControlStates(*) {
    global MainGui
    isWl := MainGui["WhitelistMode"].Value ? true : false
    MainGui["WhitelistBox"].Enabled := isWl
    MainGui["WhitelistInput"].Enabled := isWl
    MainGui["BtnAddIP"].Enabled := isWl
    MainGui["BtnRemoveIP"].Enabled := isWl
}

ReadConfigFromGui() {
    global MainGui, WhitelistBox, CONFIG_FIELDS
    cfg := Map()
    for f in CONFIG_FIELDS {
        ctrl := MainGui[f.ctrl]
        switch f.type {
            case "bool":
                cfg[f.key] := ctrl.Value ? "true" : "false"
            case "list":
                cfg[f.key] := ctrl.Text
            default:
                cfg[f.key] := Trim(ctrl.Value)
        }
    }
    if (MainGui["ProtoAuto"].Value) {
        cfg["protocol.ipv4"] := "auto"
        cfg["protocol.ipv6"] := "auto"
    } else {
        cfg["protocol.ipv4"] := (MainGui["ProtoIPv4Only"].Value || MainGui["ProtoBoth"].Value) ? "true" : "false"
        cfg["protocol.ipv6"] := (MainGui["ProtoIPv6Only"].Value || MainGui["ProtoBoth"].Value) ? "true" : "false"
    }
    if (MainGui["Browser"].Text == "disabled") {
        cfg["browserLaunch.enabled"] := "false"
    } else {
        cfg["browserLaunch.enabled"] := "true"
        cfg["browserLaunch.browser"] := MainGui["Browser"].Text
    }
    cfg["whitelist"] := ControlGetItems(WhitelistBox)
    return cfg
}

SaveAllConfig(*) {
    global App, INI_FILE, MainGui

    cfgPath := ResolveConfigPath()
    if (cfgPath == "") {
        MsgBox("Set your SillyTavern directory in Manager Settings first.", "Directory Not Set", 48)
        return
    }

    portVal := Trim(MainGui["Port"].Value)
    if (portVal == "" || !IsInteger(portVal) || Integer(portVal) < 1 || Integer(portVal) > 65535) {
        MsgBox("Port must be a valid integer between 1 and 65535.", "Invalid Port", 48)
        return
    }

    MainGui["StartupFlags"].Value := NormalizeArgs(MainGui["StartupFlags"].Value)
    App.StartupFlags := MainGui["StartupFlags"].Value
    IniWrite(App.StartupFlags, INI_FILE, "Manager", "StartupFlags")

    try {
        WriteServerConfig(cfgPath, ReadConfigFromGui())
        MsgBox("Saved server configuration to:`n" cfgPath, "Save Complete", 64)
    } catch as err {
        MsgBox(err.Message, "Save Error", 16)
    }
}

; ============================================================================
; 8. STARTUP FLAGS SYNC
; ============================================================================
NormalizeArgs(text) {
    return Trim(RegExReplace(text, "\s*[\r\n]+\s*", " "))
}

OnFlagItemCheck(lv, item, isChecked) {
    global App, MainGui, FLAG_LIBRARY
    if (App.IsSyncingFlags || !item)
        return

    flagName := FLAG_LIBRARY[item][1]
    defaultArg := FLAG_LIBRARY[item][2]
    current := NormalizeArgs(MainGui["StartupFlags"].Value)

    ; Remove existing occurrence of this flag (with or without an arg)
    updated := RemoveFlagFromText(current, flagName)
    if (isChecked) {
        addition := (defaultArg != "") ? flagName " " defaultArg : flagName
        updated := (updated != "") ? updated " " addition : addition
    }

    App.IsSyncingFlags := true
    MainGui["StartupFlags"].Value := updated
    App.IsSyncingFlags := false
}

OnFlagDoubleClick(lv, rowNum) {
    global MainGui
    if (!rowNum)
        return

    isChecked := (lv.GetNext(rowNum - 1, "Checked") == rowNum)
    lv.Modify(rowNum, isChecked ? "-Check" : "+Check")
    OnFlagItemCheck(lv, rowNum, !isChecked)
    MainGui["MainTabs"].Choose(1)
}

SyncFlagListFromEdit() {
    global App, MainGui, LVFlags, FLAG_LIBRARY
    if (App.IsSyncingFlags)
        return

    App.IsSyncingFlags := true
    flagsText := NormalizeArgs(MainGui["StartupFlags"].Value)
    Loop FLAG_LIBRARY.Length {
        flagName := FLAG_LIBRARY[A_Index][1]
        hasFlag := RegExMatch(flagsText, "(?:^|\s)" RegExEscape(flagName) "(?=\s|$)") ? true : false
        LVFlags.Modify(A_Index, hasFlag ? "+Check" : "-Check")
    }
    App.IsSyncingFlags := false
}

RemoveFlagFromText(text, flagName) {
    if (text == "")
        return ""
    pattern := "(?:^|\s)" RegExEscape(flagName) "(?:\s+(?!--)\S+)?"
    return NormalizeArgs(RegExReplace(text, pattern, " "))
}

RegExEscape(str) {
    return RegExReplace(str, "[.*+?^${}()|[\]\\]", "\$0")
}

; ============================================================================
; 9. SERVER PROCESS MANAGEMENT & CONSOLE EMBEDDING
; ============================================================================
BuildCommandLine() {
    global App, MainGui
    flags := IsSet(MainGui) && MainGui is Gui
        ? NormalizeArgs(MainGui["StartupFlags"].Value)
        : NormalizeArgs(App.StartupFlags)

    cmd := '"' ResolveNodePath() '" server.js'
    if (flags != "")
        cmd .= " " flags
    return cmd
}

CopyCommandLine(*) {
    A_Clipboard := BuildCommandLine()
    ShowShortTooltip("CLI Command copied to clipboard!")
}

ToggleServerState(*) {
    global App
    if (App.LaunchedPid && ProcessExist(App.LaunchedPid))
        StopServer()
    else
        LaunchServer(false)
}

LaunchServer(isAutoStart := false) {
    global App, MainGui

    if (App.STDir == "" || !DirExist(App.STDir)) {
        if (!isAutoStart)
            MsgBox("Set your SillyTavern directory in Manager Settings first.", "Directory Missing", 48)
        return false
    }

    stDir := RTrim(App.STDir, "\")
    if (!FileExist(stDir "\server.js")) {
        if (!isAutoStart)
            MsgBox("server.js not found in:`n" stDir "`n`nVerify your SillyTavern directory.", "server.js Missing", 48)
        return false
    }

    if (App.LaunchedPid && ProcessExist(App.LaunchedPid)) {
        if (MsgBox("SillyTavern is already running. Stop it and relaunch?", "Server Running", 4) == "Yes")
            ResetServerState()
        else
            return false
    }

    cmd := BuildCommandLine()
    EnvSet("NODE_ENV", "production")

    if (isAutoStart) {
        try {
            Run(cmd, stDir, "Min")
            return true
        } catch as err {
            MsgBox("Auto-Start failed:`n" err.Message, "Launch Error", 16)
            return false
        }
    }

    MainGui["MainTabs"].Choose(2)
    DetectHiddenWindows(true)

    try {
        Run(cmd, stDir, "Hide", &pid)
    } catch as err {
        MsgBox("Failed to start Node.js:`n" err.Message "`n`nCommand:`n" cmd, "Launch Error", 16)
        MainGui["MainTabs"].Choose(1)
        return false
    }

    App.LaunchedPid := pid
    App.EmbeddedHwnd := 0

    Loop 50 {
        Sleep(100)
        if (App.LaunchedPid && (hwnd := WinExist("ahk_pid " App.LaunchedPid))) {
            App.EmbeddedHwnd := hwnd
            break
        }
        if (App.LaunchedPid && !ProcessExist(App.LaunchedPid))
            break
    }

    if (!App.EmbeddedHwnd || !WinExist("ahk_id " App.EmbeddedHwnd)) {
        MsgBox("Failed to capture server console window.`n`nCommand:`n" cmd, "Launch Error", 48)
        ResetServerState()
        UpdateServerUiState(false)
        MainGui["MainTabs"].Choose(1)
        return false
    }

    try {
        DllCall("SetParent", "Ptr", App.EmbeddedHwnd, "Ptr", MainGui.Hwnd)
        WinSetStyle("-0xC00000", "ahk_id " App.EmbeddedHwnd)
        WinSetStyle("-0x40000", "ahk_id " App.EmbeddedHwnd)
        WinSetStyle("-0x80000", "ahk_id " App.EmbeddedHwnd)
        FitEmbeddedConsole()
        WinShow("ahk_id " App.EmbeddedHwnd)
    } catch as err {
        MsgBox("Failed to embed console window:`n" err.Message, "Embed Error", 48)
        ResetServerState()
        UpdateServerUiState(false)
        MainGui["MainTabs"].Choose(1)
        return false
    }

    UpdateServerUiState(true)
    TrayTip("SillyTavern started (PID " App.LaunchedPid ")", "Tavern-Man")
    return true
}

StopServer() {
    global App
    if (App.LaunchedPid && ProcessExist(App.LaunchedPid)) {
        ResetServerState()
        UpdateServerUiState(false)
        TrayTip("SillyTavern stopped.", "Tavern-Man")
    }
}

ResetServerState() {
    global App
    DetectHiddenWindows(true)
    if (App.EmbeddedHwnd && WinExist("ahk_id " App.EmbeddedHwnd)) {
        WinHide("ahk_id " App.EmbeddedHwnd)
        WinClose("ahk_id " App.EmbeddedHwnd)
    }
    if (App.LaunchedPid && ProcessExist(App.LaunchedPid)) {
        try
            ProcessClose(App.LaunchedPid)
    }
    App.LaunchedPid := 0
    App.EmbeddedHwnd := 0
}

FitEmbeddedConsole() {
    global App, MainGui
    MainGui["ConsoleBg"].GetPos(&cX, &cY, &cW, &cH)
    WinMove(cX + 2, cY + 2, cW - 4, cH - 4, "ahk_id " App.EmbeddedHwnd)
}

WatchServer() {
    global App, MainGui
    if (!App.LaunchedPid || ProcessExist(App.LaunchedPid))
        return

    ResetServerState()
    UpdateServerUiState(false)
    MainGui["MainTabs"].Choose(1)
    MsgBox("The SillyTavern server process exited unexpectedly.", "Server Exited", 48)
}

UpdateServerUiState(isRunning) {
    global App, MainGui, StatusBar
    if (isRunning) {
        port := Trim(MainGui["Port"].Value)
        StatusBar.SetText(" Status: Running - Port " (port != "" ? port : "8000") " (PID: " App.LaunchedPid ")")
        MainGui["BtnToggleServer"].Text := "Stop Server"
        MainGui["BtnTabStart"].Enabled := false
        MainGui["BtnTabStop"].Enabled := true
        MainGui["BtnTabRestart"].Enabled := true
        A_TrayMenu.Disable("Start Server")
        A_TrayMenu.Enable("Stop Server")
        A_TrayMenu.Enable("Restart Server")
        A_IconTip := "Tavern-Man (Running)"
    } else {
        suffix := (App.STDir == "") ? " (Set SillyTavern folder in Manager Settings)" : ""
        StatusBar.SetText(" Status: Stopped" suffix)
        MainGui["BtnToggleServer"].Text := "Launch Server"
        MainGui["BtnTabStart"].Enabled := true
        MainGui["BtnTabStop"].Enabled := false
        MainGui["BtnTabRestart"].Enabled := false
        A_TrayMenu.Enable("Start Server")
        A_TrayMenu.Disable("Stop Server")
        A_TrayMenu.Disable("Restart Server")
        A_IconTip := "Tavern-Man (Stopped)"
    }
    SetTrayStateIcon(isRunning)
}

SetTrayStateIcon(isRunning) {
    if (isRunning) {
        if (A_IsCompiled)
            TraySetIcon(A_ScriptFullPath, -160)
        else if (FileExist(A_ScriptDir "\assets\tray_running.ico"))
            TraySetIcon(A_ScriptDir "\assets\tray_running.ico")
    } else {
        if (A_IsCompiled)
            TraySetIcon(A_ScriptFullPath)
        else if (FileExist(A_ScriptDir "\assets\icon.ico"))
            TraySetIcon(A_ScriptDir "\assets\icon.ico")
    }
}

; ============================================================================
; 10. TOOLTIP HELPERS
; ============================================================================
ShowShortTooltip(text) {
    ToolTip(text)
    SetTimer(() => ToolTip(), -2000)
}

ShowTooltipBelowRect(hwnd, rect, text, offsetX) {
    DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", rect.Ptr)
    DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", rect.Ptr + 8)
    prevMode := A_CoordModeToolTip
    CoordMode("ToolTip", "Screen")
    ToolTip(text, NumGet(rect, 0, "Int") + offsetX, NumGet(rect, 12, "Int") + 2)
    CoordMode("ToolTip", prevMode)
}

OnMouseMove(wParam, lParam, msg, hwnd) {
    static prevKey := ""
    global WhitelistBox, LVFlags, FLAG_LIBRARY

    if (hwnd == WhitelistBox.Hwnd) {
        res := DllCall("SendMessage", "Ptr", hwnd, "UInt", 0x01A9, "Ptr", 0, "Ptr", lParam)
        itemIdx := (res & 0xFFFF) + 1
        isOutside := (res >> 16) & 0xFFFF

        try
            items := ControlGetItems(WhitelistBox)
        catch
            items := []

        if (!isOutside && itemIdx > 0 && itemIdx <= items.Length) {
            key := hwnd ":" itemIdx
            if (key != prevKey) {
                prevKey := key
                rect := Buffer(16, 0)
                DllCall("SendMessage", "Ptr", hwnd, "UInt", 0x0198, "Ptr", itemIdx - 1, "Ptr", rect)
                ShowTooltipBelowRect(hwnd, rect, items[itemIdx], 16)
            }
            return
        }
    } else if (hwnd == LVFlags.Hwnd) {
        lvhti := Buffer(24, 0)
        NumPut("Int", lParam & 0xFFFF, "Int", (lParam >> 16) & 0xFFFF, lvhti, 0)
        rowIdx := DllCall("SendMessage", "Ptr", hwnd, "UInt", 0x1039, "Ptr", 0, "Ptr", lvhti.Ptr, "Int")

        if (rowIdx >= 0 && rowIdx < FLAG_LIBRARY.Length && NumGet(lvhti, 16, "Int") == 3) {
            key := hwnd ":" rowIdx
            if (key != prevKey) {
                prevKey := key
                rect := Buffer(16, 0)
                NumPut("Int", 0, "Int", 3, rect, 0)
                DllCall("SendMessage", "Ptr", hwnd, "UInt", 0x1038, "Ptr", rowIdx, "Ptr", rect.Ptr)
                ShowTooltipBelowRect(hwnd, rect, FLAG_LIBRARY[rowIdx + 1][4], 6)
            }
            return
        }
    }

    if (prevKey != "") {
        ToolTip()
        prevKey := ""
    }
}
