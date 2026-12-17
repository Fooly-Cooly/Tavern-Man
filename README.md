<div align="center">

  <img src="assets/256.png" width="128" alt="Tavern-Man Icon" />
  <h1>Tavern-Man</h1>

  <p><strong>A lightweight AutoHotkey v2 configuration manager and process wrapper for SillyTavern on Windows.</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Status-Active-2ea44f.svg" alt="Status" />
    <img src="https://img.shields.io/badge/License-GPLv3-blue.svg" alt="License" />
    <img src="https://img.shields.io/badge/AutoHotkey-v2.0-334455.svg" alt="AutoHotkey v2" />
    <img src="https://img.shields.io/badge/Platform-Windows%2010%2F11-0078d4.svg" alt="Windows" />
  </p>

  <p>
    <a href="#overview">Overview</a> •
    <a href="#features">Features</a> •
    <a href="#technologies-used">Technologies</a> •
    <a href="#getting-started">Getting Started</a> •
    <a href="#authorship--links">Authorship</a>
  </p>

</div>

---

## Overview

**Tavern-Man** gives you a native Win32 desktop UI for managing [SillyTavern](https://github.com/SillyTavern/SillyTavern)'s server configuration (`config.yaml`), optional CLI startup overrides, and live server console—without editing YAML files by hand or keeping extra terminal windows open.

<p align="center">
  <img src="assets/preview.png" alt="Tavern-Man Preview" width="680" />
</p>

---

## Features

- **Server Config**:
  - **IP Whitelist**: Toggle `whitelistMode` (greying out controls when disabled) and add/remove allowed IPs or CIDR ranges with hover tooltips.
  - **Network & Listener**: Configure protocol mode (`Auto`, `IPv4`, `IPv6`, `Both`), `port`, `listen` (`Allow Remote`), `listenAddress` (`ipv4` / `ipv6`), `enableForwardedWhitelist`, and `dnsPreferIPv6`.
  - **Security & Authentication**: Configure `basicAuthMode`, `basicAuthUser` (`username` / `password`), `enableUserAccounts`, `enableDiscreetLogin`, and `perUserBasicAuth`.
  - **Browser & SSL**: Configure `browserLaunch` (`disabled`, `default`, `chrome`, `firefox`, `edge`) and `ssl` (`enabled`, `certPath`, `keyPath` with file pickers).
  - **Non-Destructive YAML Updates**: Updates only managed keys in `config.yaml` while preserving all other settings and inline comments, with a **Copy Command** button to copy the exact `node.exe server.js` CLI invocation to the clipboard.
- **Server Output**: Launches `node.exe server.js` (`NODE_ENV=production`) and embeds the live console directly inside the tab, with **Start**, **Stop**, and **Restart** controls plus system tray management.
- **Startup Flags**: Browse optional SillyTavern CLI override flags (with hover tooltips for full descriptions) and check or double-click rows to toggle them.
- **Manager Settings**: Set your SillyTavern directory and optional `node.exe` path, plus **Start with Windows**, **Start Server on Launch**, and **Minimize to Tray** behavior.

---

## Technologies Used

- **AutoHotkey v2.0** (`#Requires AutoHotkey v2.0`, native Win32 GUI & `SetParent` console embedding)
- **Windows Registry** (`HKCU\Software\Microsoft\Windows\CurrentVersion\Run` for per-user startup)
- **Node.js** (runs SillyTavern's `server.js`)

---

## Getting Started

### Requirements

* **OS:** Windows 10 / 11
* **Runtime:** [AutoHotkey v2.0+](https://www.autohotkey.com/)
* **Backend:** [Node.js](https://nodejs.org/) and [SillyTavern](https://github.com/SillyTavern/SillyTavern)

### Run from Source

1. Clone this repository:
   ```powershell
   git clone https://github.com/Fooly-Cooly/Tavern-Man.git
   cd Tavern-Man
   ```
2. Run `Tavern-Man.ahk`.
3. Open **Manager Settings** and select your SillyTavern directory (the folder containing `server.js` and `config.yaml`).
4. Adjust settings on **Server Config**, click **Save Config**, and click **Launch Server**.

### Compile to Executable

Run `make.bat` to compile `Tavern-Man.ahk` with `assets\icon.ico` into `bin\Tavern-Man.exe` using `Ahk2exe.exe`. Keep your local `Tavern-Man.ini` alongside `bin\Tavern-Man.exe` if running the compiled build.

---

## Authorship & Links

* **Author:** [Fooly-Cooly](https://github.com/Fooly-Cooly)
* **Portfolio:** [fooly-cooly.github.io](https://fooly-cooly.github.io/)
* **License:** [GPLv3](LICENSE)
* **Built Upon:** [Llama-Bay](https://github.com/Fooly-Cooly/Llama-Bay) — adapted the tabbed Win32 UI, tray lifecycle, and `SetParent` console embedding from `llama-server.exe` preset management to SillyTavern `config.yaml` and `node.exe server.js` management, adding a non-destructive YAML reader/writer, checked CLI flag reference with hover tooltips, `Start with Windows` registry toggle, and working-set trimming after Shell dialogs.
