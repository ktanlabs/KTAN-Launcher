<p align="center">
  <img src="assets/ktan-logo.png" width="160" alt="KTAN Launcher logo">
</p>

<h1 align="center">KTAN Launcher</h1>

<p align="center">Minecraft: Java Edition on iPhone and iPad · Rust / Horizon engine</p>

<p align="center">
  English · <a href="README.tr.md">Türkçe</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/releases">Releases</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/issues">Issues</a>
</p>

KTAN Launcher is an open-source launcher that runs Minecraft: Java Edition on iPhone and iPad. The game runs on the Horizon Rust client and renders with Metal through wgpu. Game resources are prepared directly on the device, so no computer is needed.

![KTAN Launcher gameplay](assets/readme/gameplay.webp)

## Features

- iOS / iPadOS 15.0 or later, arm64, landscape
- Metal rendering that follows the display refresh rate (60 / 120 Hz)
- Microsoft premium, third-party Yggdrasil and offline accounts
- Version, mod, shader and resource pack management, with a built-in mod community and download center
- Editable touch layouts: key position, size, opacity, macros and four scenes (in-game, inventory, pause menu, chat)
- Keypad or Touchpad, crosshair or touch mode, joystick dead zone and safe zone, tap-and-hold controls and the TouchController touch mod
- Menu-only close button in the top-right corner for inventory and pause screens
- External keyboard and mouse support, custom menu cursors, gyroscope look and sensitivity settings
- On-device resource download and verification, using BMCLAPI by default with automatic fallback to the official source
- LAN and server multiplayer, plus direct multiplayer
- Yes Steve Model (YSM) Lab: import open model folders, preview textured models, bind animations and choose per-entity skins
- Bedrock `poly_mesh` support and in-game per-entity model picker
- Dark, light and system themes
- Fully localized interface in Turkish and English

## Installation

Get the IPA from [Releases](https://github.com/ktanlabs/KTAN-Launcher/releases).

Release builds are unsigned. Sign the IPA with your own Apple developer certificate or a sideload tool before installing it. The package contains only KTAN Launcher code. On first launch the app reads the official Mojang version manifest and verifies the game files. Files download from BMCLAPI by default and fall back to the official source on failure. You can also switch to the official source on the same settings page. Keep the app in the foreground while resources are prepared.

Online login and multiplayer need a valid Microsoft account with Minecraft: Java Edition ownership.

## How it works

KTAN Launcher uses Horizon as its game engine. The launcher owns the interface, iOS platform integration, input and resource preparation. Horizon provides the Java Edition client logic, world and rendering; KTAN Launcher pins an upstream revision, builds it as an arm64 static library and connects it to UIKit life cycle through a C ABI.

Game files are downloaded directly by the device. Neither the repository nor the release packages contain proprietary Minecraft assets.

## On-device Rust resource export and assembly chain

KTAN Launcher includes a Rust resource export and on-device assembly chain ported and integrated by the authors. It lets the iPhone generate the data tables Horizon needs from the player's own `client.jar`, instead of relying on a pre-generated `ship.hzr3` or running resource tools on a computer.

Resource preparation steps:

1. Read the current version's `client.jar` and resource index from the official Mojang manifest
2. `hzr-export` reads the JAR bytecode and Minecraft data files on the device
3. Generate 38 data table groups (blocks, items, commands, collision, mobs, rendering, structures, creative mode and more)
4. `hzr-device` assembles the tables into a local resource directory
5. Write `horizon-resources.json` and the preparation marker
6. All original files and generated data stay on the device

## Build from source

You need macOS, Xcode and the Rust toolchain. Full steps are in [docs/project-notes.md](docs/project-notes.md).

```bash
rustup target add aarch64-apple-ios wasm32-unknown-unknown
HORIZON_DIR="$PWD/.local/horizon" bash scripts/prepare-horizon.sh
HORIZON_DIR="$PWD/.local/horizon" PROFILE=release bash scripts/build-launcher.sh
```

Artifacts are written to `dist/`. The build script also writes a manifest with the commit hash and workspace status. The bundled iOS workflow (`.github/workflows/ios-build.yml`) builds and verifies the IPA on push to `main`.

Optional signing environment variables for `ios/build.sh`:

- `KTAN_SIGNING_PROFILE`: path to an Apple provisioning profile for `com.ktan.launcher`
- `KTAN_SIGNING_IDENTITY`: SHA-1 fingerprint of a signing certificate inside that profile

Without these variables the build signs ad-hoc, so the IPA stays re-signable with Sideloadly or AltStore.

## Notes

KTAN Launcher is not affiliated with or endorsed by Mojang or Microsoft. The repository does not include game JARs, resource indexes, textures, sounds or other official content, and it does not host game resource mirrors. See [docs/project-notes.md](docs/project-notes.md) for copyright notes, resource distribution rules, build details and the TouchController port.

The project is released under [LGPL-3.0](LICENSE). Third-party components keep their own licenses.

## Developers

**ZRXMAXLNX & 可心** — original NCLR authors  
**KTAN Launcher** is a fork with Turkish and English localization, KTAN branding and an expanded touch system.

Thanks to Horizon, Starling, winit, TouchController and all contributors.
