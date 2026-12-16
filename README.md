<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="MacHelper/Web/logo-mark-dark.png">
    <img src="MacHelper/Web/logo-mark.png" width="240" alt="JoonLab">
  </picture>
</p>

<h1 align="center">MacPilot</h1>

<p align="center">
  <b>Turn your Mac into a wireless trackpad, keyboard & Stream-Deck — controlled from any phone's browser.</b><br>
  <b>No app to install. Open source. Built end-to-end with Claude Code.</b>
</p>

<p align="center">
  아이폰·아이패드·안드로이드 어디서든 <b>브라우저만 열면</b> 맥을 마우스/키보드/단축키 패널로 조작. 앱 설치 0.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-MIT-A50034">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-8A8D8F">
  <img src="https://img.shields.io/badge/phone-no%20app%20needed-85714D">
  <img src="https://img.shields.io/badge/built%20with-Claude%20Code-6B6B6B">
</p>

## 🎬 Demo

<p align="center">
  <img src="docs/macpilot-demo.gif" width="300" alt="MacPilot demo">
</p>

<p align="center">
  <a href="https://pub-81d14e6ebfb841109968e9c0ee057d1b.r2.dev/macpilot/macpilot-demo.mp4">▶︎ Open as mp4 file</a>
</p>

---

## What is this?

MacPilot runs a tiny **menu-bar helper on your Mac** that serves a web app over your local Wi-Fi.
Open the URL on **any phone or tablet** and you get a full **trackpad + keyboard + customizable shortcut/macro deck** — all in the browser.

- **No App Store. No install on the phone.** Just open a URL (or scan the QR in the menu bar).
- Works on **iOS, iPadOS, Android** — anything with a browser.
- **Free & open source** — a replacement for paid apps like *Remote Mouse*, *Unified Remote*, etc.

> 원래 비슷한 기능은 유료 앱을 결제해서 써야 했지만, 이건 무료 오픈소스이고 **폰에 앱을 깔 필요조차 없습니다.**

## ✨ Highlights

- 🖱️ **Real-trackpad feel** — cursor with pointer acceleration, tap / double-tap / right-click, tap-and-drag, two-finger scroll **with momentum**, **pinch-zoom**, and **three-finger swipes** (Mission Control / spaces-style)
- ⌨️ **Full keyboard** — types real text incl. **Korean & emoji** (Unicode), plus held-modifier combos (hold ⌘ and type)
- 🎛️ **Stream-Deck-style deck** — folders, swipeable pages, and buttons for:
  - Shortcuts up to **4-key combos** (⌘⌃⇧⌥ + any key)
  - Text snippets · **App / link / deep-link launch** (pick from your installed apps, with icons)
  - **Multi-step macros** (key → delay → text → launch, in sequence)
  - Per-button **icons & colors**, **drag-to-reorder**, move between folders
  - → covers much of what a hardware **Stream Deck** does — on a device you already own, for free
- 🖥️ **Screen mirroring** — see the Mac screen on the phone and tap it to click (macOS 14+, see [화면 미러링](#화면-미러링))
- 🔊 **System controls** — **volume** up / down / mute and **screen brightness**, right from the deck (with the native macOS HUD)
- 🔁 **Deck synced across devices** — the Mac stores it, so iPhone & iPad share the same deck
- 🎨 **Polished UI** — LG-inspired theme, **light / dark / system** toggle, adjustable sensitivity
- 🛰️ **Always-on local server** — runs via `launchd`; auto-starts at login, auto-restarts. No Xcode needed after setup.
- 🔒 **Local only** — everything stays on your Wi-Fi; nothing goes to the cloud.

## How it works

```
 Phone / Tablet (any browser)                 Your Mac (menu-bar helper)
 ┌───────────────────────┐   Wi-Fi / LAN     ┌──────────────────────────┐
 │  Trackpad · Keyboard  │  HTTP + WebSocket │  NWListener web server    │
 │  Deck (shortcuts/macro)│ ───────────────▶ │  → CGEvent (mouse/keys)   │
 └───────────────────────┘                   │  → open (apps/links)      │
        (just a URL)                          └──────────────────────────┘
```

The web client is **served by the Mac itself** and is plain HTML/CSS/JS with **zero external dependencies**. The Mac side is a small **Swift** menu-bar app that hand-rolls the HTTP+WebSocket server (no frameworks) and injects input via Quartz Event Services (`CGEvent`).

## Requirements

- **macOS 13+** (built & tested on macOS 26, Apple Silicon)
  - 화면 미러링만 **macOS 14 이상**에서 됩니다. 미러 코드(`ScreenStreamer`)가 `@available(macOS 14.0, *)` 로 묶여 있어서, macOS 13 에서는 나머지 기능만 동작하고 미러 탭에 "macOS 14 이상 필요" 가 뜹니다. 빌드 대상(`project.yml` 의 `deploymentTarget`)은 13.0 입니다.
- **Xcode 16+** and **XcodeGen** (`brew install xcodegen`) — to build, once, on the Mac
- A phone/tablet on the **same Wi-Fi** as the Mac

## Install

```bash
git clone https://github.com/joonlab/MacPilot.git
cd MacPilot
brew install xcodegen          # if you don't have it
xcodegen generate
open MacPilot.xcodeproj
```

1. In Xcode → target **MacPilotHelper** → **Signing & Capabilities** → set **Team** to your Apple ID (a free account works).
2. **Run** (▶). A 📡 icon appears in the menu bar.
3. Click the menu-bar icon → **grant Accessibility** (System Settings → Privacy & Security → Accessibility → enable *MacPilot Helper*). Required for input injection — one time, persists.
4. On your phone, open the **`http://<your-mac-name>.local:8765`** shown in the menu (or scan the QR).

### Run it as an always-on server (recommended)

```bash
./deploy.sh
```

Builds a Release app into `~/Applications` and installs a **launchd LaunchAgent** so it starts at login and auto-restarts — **you never need to open Xcode again.** See **[SERVER.md](SERVER.md)** for management commands.

### Access it from another network (venue Wi-Fi, cellular)

The `.local` / LAN address only works when the phone is on the **same Wi-Fi** — and public
networks often block mDNS and isolate clients, so it fails on the road. Run
[Tailscale](https://tailscale.com) on **both the Mac and the phone** (same account) and the
menu-bar app also shows a **Tailscale address** (a stable `100.x.y.z:8765`) that connects
device-to-device, encrypted, from **any** network — without exposing anything to the public
internet. It's the recommended way to use MacPilot while traveling.

## Gesture reference

| Gesture (on phone trackpad) | Action on Mac |
|---|---|
| 1-finger move / tap | Move cursor / left click |
| Double-tap | Double click |
| Tap then drag | Drag (select / move) |
| Two-finger drag | Scroll (with momentum) |
| Two-finger pinch | Zoom (⌘+/−) |
| Three-finger ←→ | ⌘← / ⌘→ |
| Three-finger ↑ / ↓ | Mission Control / App Exposé |
| **Left / Right click buttons** (below the pad) | Click — or **press-and-hold + drag on the pad** for a real drag-select / move |

## 화면 미러링

웹 화면 아래쪽 **미러** 탭을 열면 맥 화면이 폰에 보이고, 그 화면을 직접 눌러 조작할 수 있습니다.

| 폰에서 | 맥에서 |
|---|---|
| 탭 | 그 위치 왼쪽 클릭 |
| 길게 누르기(0.5초) | 그 위치 오른쪽 클릭 |
| 한 손가락 끌기 | 그 위치에서 드래그 |
| 두 손가락 끌기 | 그 위치에서 스크롤 |
| 모니터 이름 버튼(모니터가 2대 이상일 때) | 보여 줄 모니터 바꾸기 |
| ⛶ 버튼 | 미러 화면을 전체 화면으로 |

동작 방식
- 맥은 ScreenCaptureKit 으로 화면을 받아 JPEG 로 압축해 같은 WebSocket 으로 보냅니다(바이너리 프레임, 8바이트 머리말 + JPEG). 소리는 보내지 않습니다.
- 보는 기기가 하나도 없으면 캡처를 멈춥니다. 앞 프레임을 아직 다 못 보낸 기기에는 새 프레임을 건너뜁니다.
- 처음 켤 때 **화면 기록 권한**이 필요합니다. 시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 기록에서 *MacPilot Helper* 를 켭니다. 권한이 없으면 미러 탭에 "화면 기록 권한 필요" 가 뜹니다.

자동 화질
- 브라우저가 2초마다 `{"t":"ping","id":N}` 을 보내고 맥이 `{"t":"pong","id":N}` 으로 바로 답합니다. 보낸 때부터 받은 때까지가 왕복 지연(RTT)이고, 최근 5개의 중앙값을 씁니다. 미러 프레임과 같은 연결을 쓰므로 미러링 중의 실제 지연이 반영됩니다.
- 중앙값에 따라 아래 단계 중 하나를 고르고, 단계가 바뀌면 맥에 새 설정을 보냅니다. 상태 줄에 `왕복 12ms · 1100px 12fps` 처럼 지금 값이 보입니다.

| 왕복 지연 | 긴 변 | fps | JPEG 품질 |
|---|---|---|---|
| 12ms 이하 | 1400px | 15 | 0.62 |
| 30ms 이하 | 1100px | 12 | 0.55 |
| 60ms 이하 | 900px | 10 | 0.50 |
| 그 이상 | 720px | 8 | 0.45 |

- 측정 전에는 1100px 단계로 시작합니다. 느려지면 바로 내리고, 빨라질 때는 윗 단계 한도의 75% 이하일 때 한 단계씩만 올립니다. 화질을 올리면 프레임이 커져 지연이 다시 느는데, 이때 단계가 계속 오르내리지 않게 하려는 것입니다.
- 브라우저 `localStorage` 의 `macpilot.settings.v1` 에서 `mirrorQuality` 를 `"high"`(2560px·24fps) 나 `"max"`(3840px·30fps) 로 바꾸면 지연과 상관없이 그 값을 씁니다. 화면에 이 설정을 바꾸는 메뉴는 아직 없습니다.
- 한 맥의 캡처 설정은 하나라서, 여러 기기가 동시에 미러를 보면 마지막으로 설정을 보낸 기기의 값을 모두가 받습니다.

## 검사 실행

```bash
node --test tests/web/mirror-tier.test.js   # 자동 화질 단계 고르기 (Node 18+)
tests/swift/run.sh                          # ping/pong 해석 (swiftc)
```

둘 다 앱을 띄우지 않고, 포트를 열지 않고, 권한도 쓰지 않습니다.

## Architecture

```
MacHelper/Sources/        Swift menu-bar helper
  HelperServer.swift        NWListener: HTTP + WebSocket, deck sync, app list
  HTTPWebSocketConnection   hand-rolled HTTP + WS framing (no dependencies)
  EventInjector.swift       CGEvent mouse/keyboard/scroll + text + macros
  ScreenStreamer.swift      화면 미러링(ScreenCaptureKit → JPEG → WS, macOS 14+)
  Pairing.swift             선택형 PIN 페어링(쿠키)
  AppList / DeckStore       installed-app scan, deck persistence
MacHelper/Web/            Web client (served to the phone)
  index.html / style.css / app.js   vanilla, no framework
project.yml               XcodeGen project definition
deploy.sh                 build → ~/Applications → launchd restart
tests/                    node·swiftc 검사(앱 실행 없이)
```

## Windows support (experimental)

A separate **Windows helper** (C# / .NET 9) lives under [`WindowsHelper/`](WindowsHelper/) and reuses the
**same web client and WebSocket protocol** — the macOS build is untouched. It runs as a tray app:
a `TcpListener` HTTP+WebSocket server + Win32 `SendInput` injection, **zero runtime NuGet dependencies**.

<p align="center">
  <img src="docs/img/windows-architecture.png" width="760" alt="MacPilot Windows port architecture: phone browser → Wi-Fi/LAN HTTP+WebSocket:8765 → Windows helper (TcpListener, Command Dispatcher, SendInput, app launch, volume, optional PIN pairing)">
</p>

- 👉 Build / run / firewall / troubleshooting: **[docs/WINDOWS.md](docs/WINDOWS.md)**
- 👉 Port strategy & design rationale: **[docs/WINDOWS_MIGRATION_PLAN.md](docs/WINDOWS_MIGRATION_PLAN.md)**

```powershell
dotnet build .\WindowsHelper\MacPilot.Windows.sln -c Release
dotnet test  .\WindowsHelper\MacPilot.Windows.sln -c Release
dotnet run --project .\WindowsHelper\src\MacPilot.Windows
```

### Mac / Windows feature parity

| Feature | macOS | Windows |
|---|---|---|
| Trackpad move / drag / click / double-click | ✅ | ✅ |
| Two-finger scroll | ✅ | ✅ (direction tunable) |
| Keyboard shortcuts (⌘→Ctrl mapping) | ✅ | ✅ |
| Unicode text (Korean / emoji) | ✅ | ✅ |
| Macros, app/link launch | ✅ | ✅ |
| Installed-app picker | ✅ (.app) | ⚠️ Start-Menu .lnk (no UWP yet) |
| Volume up / down / mute | ✅ | ✅ |
| Screen brightness | ✅ | ⚠️ laptop panel only (WMI, best-effort) |
| 3-finger gestures / pinch-zoom | ✅ | ⚠️ best-effort key mappings (Win+Tab / Ctrl+Win+←→ / Ctrl±) |
| Screen mirroring (tap to click) | ✅ (macOS 14+) | ❌ |
| `ping` → `pong` reply (round-trip time) | ✅ | ⚠️ added in code, **not built or tested yet** (no .NET SDK on the dev Mac) |
| Always-on server | launchd | tray app (+ optional Startup shortcut, see scripts/) |
| Optional PIN pairing | ✅ (menu toggle, off by default) | ✅ `--pin` (off by default; no client change) |
| Inject into elevated/secure windows | n/a | ❌ blocked by Windows UIPI |

> Windows helper is **LAN/localhost only and unauthenticated by default**, same as macOS. See
> [docs/WINDOWS.md](docs/WINDOWS.md) for the firewall note and security guidance.

## 보안 모델

아래는 macOS 헬퍼 코드(`HelperServer`·`HTTPWebSocketConnection`·`Pairing`) 기준입니다. Windows 헬퍼는 [docs/WINDOWS.md](docs/WINDOWS.md) 의 «보안» 절을 보세요.

### 누가 접속할 수 있나
- 헬퍼는 포트 **8765** 를 맥의 **모든 네트워크 인터페이스**에서 엽니다. 특정 주소로 묶지 않습니다.
- 그래서 맥에 닿을 수 있는 기기면 접속됩니다. 같은 Wi-Fi·유선 LAN 의 기기, Tailscale 을 켰다면 같은 tailnet 의 기기, 그리고 맥 자신(`localhost`)입니다.
- 공유기에서 8765 를 포트 포워딩하면 인터넷에서도 닿습니다. **하지 마세요.**
- 연결은 평문 HTTP·WebSocket 입니다(TLS 없음). 같은 Wi-Fi 에서 패킷을 볼 수 있는 사람은 내용을 볼 수 있습니다. Tailscale 주소로 접속하면 그 구간은 Tailscale(WireGuard)이 암호화합니다.

### 접속하면 할 수 있는 것
페어링이 꺼져 있으면 접속한 브라우저 누구나 아래를 모두 할 수 있습니다. 사실상 맥 앞에 앉은 것과 같습니다.
- 마우스·키보드 입력, 글자 입력, 여러 단계 매크로
- 앱·파일 경로·URL 열기(`/usr/bin/open` 으로 실행)
- 음량·화면 밝기 조절
- 덱 읽기·덮어쓰기(`~/Library/Application Support/MacPilot/deck.json`), 설치된 앱 목록 보기
- 화면 미러링(화면 기록 권한을 준 경우): 맥 화면 보기와 그 위 클릭

### PIN 페어링 (기본 꺼짐)
메뉴바 앱의 **PIN 페어링** 스위치로 켭니다. 켜면 이렇게 동작합니다.
- 6자리 PIN 이 만들어져 메뉴바에 보입니다. 쿠키가 없는 브라우저는 웹 화면 대신 PIN 입력 페이지를 받고, WebSocket 연결은 바로 끊깁니다.
- PIN 이 맞으면 `mp_auth` 쿠키를 줍니다(`HttpOnly`, `SameSite=Lax`, 1년). 이후 같은 브라우저는 다시 묻지 않습니다. PIN 비교는 길이가 같으면 끝까지 비교하는 방식(상수 시간)입니다.
- 쿠키 값은 PIN 에서 SHA-256 으로 만든 값이라 서버를 다시 켜도 페어링이 유지됩니다. **새 PIN** 을 누르면 모든 기기의 쿠키가 무효가 됩니다.
- 스위치를 켜거나 새 PIN 을 만들면 지금 붙어 있는 연결을 모두 끊습니다.

### 알려진 한계
- **PIN 입력 횟수 제한이 없습니다.** 6자리라 경우의 수는 100만 개이고, 같은 네트워크에서 계속 시도하면 맞힐 수 있습니다.
- PIN 은 `GET /pair?pin=…` 주소에 실려 가므로 브라우저 방문 기록에 남을 수 있습니다. PIN 과 페어링 여부는 맥의 앱 설정(UserDefaults)에 평문으로 저장됩니다.
- PIN 을 아는 사람은 쿠키 값을 직접 계산할 수 있습니다. 평문 HTTP 라서 같은 Wi-Fi 에서 쿠키를 엿들으면 그 쿠키로 접속할 수 있습니다.
- WebSocket 연결 때 `Origin` 헤더를 확인하지 않습니다. 페어링이 꺼져 있으면 맥이나 같은 네트워크 기기의 브라우저에서 열린 **다른 웹 페이지**도 `ws://<맥 주소>:8765/ws` 로 연결해 입력을 보낼 수 있습니다.
- 미러 프레임은 지금 미러 탭을 연 모든 기기에 같이 갑니다.

### 맥 쪽 권한과 기록
- **손쉬운 사용** 권한: 입력 주입(CGEvent)에 필요합니다. 미러가 아닌 모든 조작이 이 권한으로 동작합니다.
- **화면 기록** 권한: 미러링에만 필요합니다. 미러를 보는 기기가 없으면 캡처를 멈춥니다.
- 진단 기록 `/tmp/macpilot-cmd.log` 는 헬퍼가 켜질 때 비워지고, 이동·스크롤·ping 을 뺀 명령의 종류·방향·버튼·키 코드만 적습니다. 입력한 글자, 매크로 내용, 열린 앱·URL 은 적지 않습니다.
- `~/Library/Application Support/MacPilot/web/` 에 같은 이름의 파일이 있으면 번들 대신 그 파일을 웹 화면으로 내보냅니다(개발용). 이 폴더에 쓸 수 있는 프로그램은 폰에 보이는 화면을 바꿀 수 있습니다.

### 권장 설정
- 집처럼 믿을 수 있는 네트워크가 아니면 **PIN 페어링을 켭니다.** 강의장·카페 Wi-Fi 에서는 꼭 켭니다.
- 밖에서 쓸 때는 포트 포워딩 대신 Tailscale 주소를 씁니다.
- 안 쓸 때는 헬퍼를 멈춥니다. `deploy.sh` 로 상시 서버를 설치했다면 메뉴바 «종료» 뒤에 launchd 가 다시 켜므로 `launchctl bootout` 으로 멈춥니다([SERVER.md](SERVER.md)).

## Credits & Attribution

Made by **Park Joon (박준) — [JoonLab](https://github.com/joonlab)**, built end-to-end with **Claude Code**.

If you **fork, modify, or redistribute** this project, please keep the credit and **link back to the original repo**:
**https://github.com/joonlab/MacPilot** — the MIT license also requires retaining the copyright & license notice.

> 이 프로젝트를 변형·재배포해서 쓰실 땐 원저작자(JoonLab / 박준)와 위 repo 링크를 표기해 주세요.

## License

[MIT](LICENSE) © 2026 Park Joon (JoonLab)
