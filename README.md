<p align="center"><img src="docs/img/icon.png" width="104" alt="BasaltBar"></p>
<h1 align="center">BasaltBar</h1>
<p align="center">Watch Basalt inference from the macOS menu bar.</p>

<p align="center">
  <a href="https://github.com/Ryuchen/BasaltBar/actions/workflows/ci.yml"><img src="https://github.com/Ryuchen/BasaltBar/actions/workflows/ci.yml/badge.svg" alt="Build and test"></a>
  <a href="https://github.com/Ryuchen/BasaltBar/releases/latest"><img src="https://img.shields.io/github/v/release/Ryuchen/BasaltBar?label=download&amp;color=147a65" alt="Latest release"></a>
  <a href="https://github.com/Ryuchen/BasaltBar/stargazers"><img src="https://img.shields.io/github/stars/Ryuchen/BasaltBar?label=Stars&amp;color=e3b341&amp;style=flat" alt="GitHub Stars"></a>
  <a href="https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md"><img src="https://img.shields.io/badge/Sponsor-%E2%99%A5-d45c80" alt="Sponsor Ryuchen"></a>
</p>

<p align="center"><a href="#quick-start">Quick start</a> · <a href="#reading-the-panel">Reading the panel</a> · <a href="#build-from-source">Build</a> · <a href="README.zh-CN.md">简体中文</a></p>

**BasaltBar** is an independent SwiftUI companion for [Basalt](https://github.com/jesdga95/basalt). Keep **Prefill** and **Decode** speed in view while a model runs on another machine. Click the menu bar to check GPU memory, see which expert groups are busy, or inspect a slot’s time to first token.

<p align="center">
  <img src="docs/img/overview.png" width="350" alt="Dark dashboard with speed charts, expert activity, hardware and slot statistics">
  <img src="docs/img/experts.png" width="350" alt="Light expanded expert map with one group selected">
  <br><sub>Native macOS panels with simulated telemetry. The screenshots use Simplified Chinese.</sub>
</p>

## Requirements

- macOS 14 or later on Apple silicon or Intel. The toolbar uses Liquid Glass on macOS 26 and later.
- A running Basalt server with the <code>api/state/stream</code> endpoint. BasaltBar runs on the Mac and reads the server’s telemetry over HTTP or HTTPS.
- Xcode 26 or later for source builds. MiSans is optional.

## Quick start

1. Download the universal ZIP and its matching <code>.sha256</code> file from [Releases](https://github.com/Ryuchen/BasaltBar/releases/latest). In the download directory, run <code>shasum -a 256 -c BasaltBar-v*.zip.sha256</code>.
2. Unzip the app, move it to Applications and launch it. Look for the hexagon in the menu bar. Release builds are ad-hoc signed and have no Apple notarization. If macOS blocks launch, you can [build locally](#build-from-source).
3. Click the hexagon and the gear. Enter the **server root** such as <code>https://basalt.example.com/</code> or <code>https://example.com/basalt/</code>. Leave off <code>/v1</code>.
4. Enter the API key if required and click **Connect** (连接服务器). The first live reading appears when the server handles a request.

Use HTTPS for remote connections. HTTP exposes the API key in transit. Reverse proxies must forward <code>api/</code> and <code>v1/</code>, stream SSE without buffering, and avoid redirects. The client starts at <code>http://127.0.0.1:8080</code>.

**Keychain** is on by default. A new key replaces the saved key for that server only after the client receives valid state data. Turn off **Save in Keychain** for a session-only key. Use **Remove saved key** to forget a saved key.

## Settings

Open the gear in the menu bar panel. These controls are available on [main](#build-from-source) and are not included in v0.1.0.

| Control | What it changes |
| --- | --- |
| Language | Choose English, Simplified Chinese (default) or Auto. Auto uses Chinese for a Chinese system language and English otherwise. |
| Theme and accent | Follow macOS or choose Light or Dark. Pick blue, teal, violet or amber. Language and appearance are saved locally as you select them. |
| Server model | Choose **Switch** to load a model or unload the active one. The panel header shows the current model. If you edit the server URL, connect to that server before switching models. |

## Reading the panel

| View | What to look for |
| --- | --- |
| Prefill and Decode | Live tokens per second, then the latest usable rates when idle. Historical prefill requires at least 512 uncached input tokens. |
| Expert map | Each cell represents a group of layer–expert pairs. Color identifies its reported tier. Brightness tracks relative lookup rate. Click to pin a group or expand the map. Dense models show weight slices. |
| Hardware | Server CPU load, used / total RAM in GiB, GPU utilization, power, temperature and VRAM. Hover over the CPU or memory to see more detail. Use the arrows to switch devices. |
| Slots | Select a slot to see prompt reuse, first-token latency, speculative decoding and expert lookups when reported. |

The panel shares one state stream with the menu bar. Model loading, unloading, pricing edits and counter resets affect the connected server. [Slot details](docs/img/slot.png)

## Build from source

```sh
git clone https://github.com/Ryuchen/BasaltBar.git
cd BasaltBar
make test
make package
open dist/BasaltBar.app
```

[GitHub Actions](.github/workflows/ci.yml) tests and packages pull requests and pushes to main or develop. A matching version tag publishes the verified ZIP and checksum. See [release instructions](docs/releasing.md).

## Development and support

I develop BasaltBar with **Orca** in my **Nexus-OPC** workflow, with help from **Codex**, **Antigravity** and **DeepSeek**. Thanks to the Basalt contributors for the engine, telemetry and web console that informed this client.

[Report an issue](https://github.com/Ryuchen/BasaltBar/issues) · [Sponsor via WeChat Pay or Alipay](https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md) · [Basalt upstream](https://github.com/jesdga95/basalt)

<table align="center">
<tr>
<td align="center"><a href="https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md"><img src="https://raw.githubusercontent.com/Ryuchen/ImageBed/c3381ac748cacf0b5601e001a5f2dc1e94762ce4/wechat.jpg" width="160" alt="WeChat Pay"></a><br>WeChat Pay</td>
<td align="center"><a href="https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md"><img src="https://raw.githubusercontent.com/Ryuchen/ImageBed/c3381ac748cacf0b5601e001a5f2dc1e94762ce4/alipay.jpg" width="160" alt="Alipay"></a><br>Alipay</td>
</tr>
</table>
