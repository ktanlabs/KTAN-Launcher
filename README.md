<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/ktan-logo-mark.png">
    <img src="assets/ktan-logo.png" width="168" alt="KTAN Launcher logo">
  </picture>
</p>

<h1 align="center">KTAN Launcher</h1>

<p align="center"><strong>Minecraft: Java Edition on iPhone and iPad</strong><br>
A touch-first iOS launcher powered by the Horizon Rust engine and Metal.</p>

<p align="center">
  <a href="README.tr.md">Türkçe</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/releases">Releases</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/issues">Issues</a> ·
  <a href="docs/project-notes.md">Documentation</a>
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/platform-iOS%20%7C%20iPadOS%2015%2B-0A84FF?style=flat-square">
  <img alt="Engine" src="https://img.shields.io/badge/engine-Horizon%20%2F%20Rust-2F6FED?style=flat-square">
  <img alt="License" src="https://img.shields.io/badge/license-LGPL--3.0-4C8DFF?style=flat-square">
  <a href="https://github.com/ktanlabs/KTAN-Launcher/actions/workflows/ios-build.yml"><img alt="Build" src="https://github.com/ktanlabs/KTAN-Launcher/actions/workflows/ios-build.yml/badge.svg"></a>
</p>

![KTAN Launcher gameplay](assets/readme/gameplay.webp)

KTAN Launcher runs Minecraft: Java Edition natively on iPhone and iPad, without a computer, a streaming service, or a separate Java runtime. Game resources are downloaded, verified, and assembled on the device itself. Horizon provides the Java Edition client, world, and renderer; KTAN Launcher adds the iOS shell, touch controls, menus, account and content management, and Turkish and English localization.

## Highlights

| | |
| --- | --- |
| **Smooth Metal rendering** | Native arm64 build with Metal via wgpu, following the display refresh rate at 60 or 120 Hz. |
| **Built for touch** | Editable button layouts, keypad or touchpad skins, crosshair or touch mode, macros, four layout scenes, and Bedrock-style tap-and-hold interaction. |
| **Virtual mouse and real mice** | An on-screen pointer with movable L/R buttons, custom cursors, scrollbar dragging in menus, plus external keyboard and mouse support. |
| **Accounts** | Microsoft premium accounts, third-party Yggdrasil services, and offline profiles. |
| **Mods and content** | Version, mod, shader, and resource pack management, with a built-in mod community and download center. |
| **Multiplayer** | LAN worlds, online servers, and direct P2P rooms joined with a six-digit invite code. |
| **On-device resources** | Reads the official Mojang manifest, downloads with BMCLAPI by default, and falls back to the official source automatically. |
| **Models and extras** | Yes Steve Model (YSM) Lab for importing, previewing, and animating models; per-entity model picker; Bedrock `poly_mesh` support. |
| **Themes and language** | Dark, light, and system appearance, with a fully localized Turkish and English interface. |

## Installation

Release builds are unsigned IPA files. Sign the IPA with your own Apple developer certificate or a sideload tool such as Sideloadly or AltStore before installing it.

1. Download the latest IPA from [Releases](https://github.com/ktanlabs/KTAN-Launcher/releases).
2. Sign and install it on an iPhone or iPad running iOS / iPadOS 15.0 or later.
3. Open KTAN Launcher and let it download and verify the game resources. Keep the app in the foreground while resources are prepared. Files come from BMCLAPI by default and switch to the official source if a file is missing, times out, or fails verification.
4. Sign in with a Microsoft account that owns Minecraft: Java Edition for online play and multiplayer. Offline profiles work without an account.

The repository and the release packages contain no Mojang or Microsoft proprietary game assets. Everything is downloaded directly by the device from official services.

## Multiplayer

- **LAN worlds:** Open a single-player world and share it on your local network.
- **Online servers:** Add and join servers with the same account and version flow as the desktop client.
- **Direct rooms:** In a single-player world, open the pause menu and choose **Play with Friends**. The host creates a room and shares a six-digit invite code; approved players connect peer-to-peer. Both sides need a compatible game version and required mods. A direct connection may fail behind strict NAT or carrier networks; switching networks or asking another player to host often helps. Only accept players you know, and remember that approved players can see your network address.

More details are in [docs/direct-multiplayer.md](docs/direct-multiplayer.md).

## How it works

KTAN Launcher pins a specific upstream Horizon revision, applies the NCLR iOS and touch patches, and compiles Horizon as an arm64 static library. A thin C ABI connects the engine to the UIKit launcher shell, while the engine handles the Java Edition client logic, world simulation, networking, and rendering.

Game files are downloaded directly by the device. Neither the repository nor CI artifacts ship Mojang assets, game JARs, resource indexes, textures, or sounds.

### On-device Rust resource pipeline

KTAN Launcher includes a Rust export and assembly chain ported and integrated by the authors. It generates the data tables Horizon needs from the player's own `client.jar`, with no pre-generated `ship.hzr3` and no desktop preparation tool:

1. Read the current version's `client.jar` and resource index from the official Mojang manifest.
2. `hzr-export` reads JAR bytecode and Minecraft data files on the device.
3. Generate 38 data table groups covering blocks, items, commands, collision, mobs, rendering, structures, creative mode, and more.
4. `hzr-device` assembles the tables into a local resource directory.
5. Write `horizon-resources.json` and the preparation marker. All source files and generated data stay on the device.

## Build from source

You need macOS, Xcode, and the Rust toolchain. Full build, signing, and copyright notes are in [docs/project-notes.md](docs/project-notes.md).

```bash
rustup target add aarch64-apple-ios wasm32-unknown-unknown
HORIZON_DIR="$PWD/.local/horizon" bash scripts/prepare-horizon.sh
HORIZON_DIR="$PWD/.local/horizon" PROFILE=release bash scripts/build-launcher.sh
```

Artifacts are written to `dist/`, together with a manifest containing the commit hash, source hashes, and workspace status. The bundled workflow [`.github/workflows/ios-build.yml`](.github/workflows/ios-build.yml) builds and verifies the IPA on every push to `main` and publishes a GitHub release when the build succeeds.

Optional signing variables for `ios/build.sh`:

- `KTAN_SIGNING_PROFILE`: path to an Apple provisioning profile for `com.ktan.launcher`
- `KTAN_SIGNING_IDENTITY`: SHA-1 fingerprint of a signing certificate inside that profile

Without these variables the build uses an ad-hoc signature, so the IPA stays re-signable with a sideload tool.

### Project layout

| Path | Contents |
| --- | --- |
| `ios/` | UIKit launcher shell, SwiftUI pages, input handling, and app icons |
| `port/` | iOS Horizon crate, `hzr-p2p`, `hzr-export` and device-side Rust crates, and the winit fork |
| `patches/` | Pinned NCLR engine overlays applied by `scripts/prepare-horizon.sh` |
| `scripts/` | Prepare, build, verification, and packaging scripts |
| `assets/` | Launcher artwork, touch sprites, cursor art, and README media |
| `docs/` | Engineering notes, multiplayer details, and port documentation |

## Notes and license

KTAN Launcher is not affiliated with or endorsed by Mojang Studios or Microsoft. Minecraft, Mojang, and Xbox are trademarks of their respective owners. See [docs/project-notes.md](docs/project-notes.md) for copyright notes, resource distribution rules, build details, and the TouchController port.

The project is released under [LGPL-3.0](LICENSE). Third-party components keep their own licenses and copyright notices.

## Credits

**ZRXMAXLNX & 可心** — original NCLR authors. KTAN Launcher is a fork with Turkish and English localization, KTAN branding, and an expanded touch system.

Thanks to Horizon, Starling, winit, TouchController, and all contributors.
