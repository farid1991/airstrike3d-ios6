# Air Strike 3D — Native 32-bit iOS 6.0 Port

A native 32-bit **iOS 6.0** port of **Air Strike 3D**, built exclusively with **Theos** (no Xcode project required). It wraps the portable C software rasterizer inside an **OpenGL ES 2.0** view with native UIKit multi-touch controls, **AudioQueue** audio, Home Screen & Spotlight icons, and iPhone 5 4-inch fullscreen support.

> **Important:** Original game assets are **not** included in this repository. You must supply your own legally owned PC copy of Air Strike 3D (`AirStrike3D.exe` and its `.apk` data archives) to build a playable package.

---

## Build Configuration

| Setting | Value |
| :--- | :--- |
| **Bundle Identifier** | `com.divogames.airstrike3d` |
| **Version** | `1.0.0` |
| **Build System** | Theos (`Makefile` + `control` + `entitlements.plist`) |
| **Target SDK / Min iOS** | iPhoneOS 6.1 SDK / iOS 6.0 |
| **Architectures** | `armv7 armv7s` (32-bit ARM) |
| **Internal Framebuffer** | `568x320` RGB565 (POT GL texture `1024x512`) |
| **Graphics Backend** | OpenGL ES 2.0 (Shader Quad) · GL_NEAREST · Aspect Fit |
| **Audio Backend** | AudioQueue (3×1024 frames, 22050 Hz, 16-bit stereo) |
| **Particle Budget** | `MAX_PART=900` (`g_ps_density=1.0f`) |
| **Frame Rate Cap** | 60 FPS (`CADisplayLink`) |
| **Virtual Pad Opacity** | `0.72` |

---

## Compatibility

### Operating System & Architectures
- **Supported iOS:** iOS 6.0 and iOS 6.1 (32-bit). Newer 32-bit versions (iOS 7–10) may run if installed with compatible entitlements/signing, though iOS 11+ dropped 32-bit app support completely.
- **CPU Architectures:** `armv7` and `armv7s`.
- **Installation Requirement:** A jailbroken device (for `.deb` installation via Cydia/dpkg/Filza/iFile) or a valid signing method for sideloading the generated `.ipa`.

### Device Matrix (Recommended Presets)

| Device | Chip / RAM | Native Display | Recommended Framebuffer |
| :--- | :--- | :--- | :--- |
| iPhone 3GS / iPod touch 4G | A4 / 256–512 MB | 3.5" 3:2 | `320x240` (60 FPS) |
| iPhone 4 / iPhone 4S | A4–A5 / 512 MB | 3.5" Retina (960×640) | `480x320` (60 FPS) |
| iPhone 5 / iPod touch 5G | A6 / 1 GB (A5 / 512 MB) | 4" Retina (1136×640) | `568x320` or `640x480` |
| iPad 2 / iPad mini (1st gen) | A5 / 512 MB | 4:3 (1024×768) | `640x480` |
| iPad 3 / iPad 4 | A5X–A6X / 1 GB | 4:3 Retina (2048×1536) | `640x480` or `960x640` |

> **iPhone 5 Fullscreen Support:** `ios/Default-568h@2x.png` (640×1136) is staged to the root of `AirStrike3D.app/Default-568h@2x.png` during build so iOS 6 activates native 4-inch fullscreen mode (`568x320` points / `1136x640` pixels) without letterboxing.

---

## Installation & Building

### Game assets are opt-in
By default packages contain **no** game assets. To bundle `data/`:

```bash
ALLOW_DATA=1 ./scripts/build_ios6_deb.sh /path/to/AirStrike3D
ALLOW_DATA=1 make package FINALPACKAGE=1
```

Without bundled assets, copy the converted `data/` folder to the device:
`/var/mobile/Documents/AirStrike3D/data` (`.deb`), or `Documents/AirStrike3D/data` inside the app sandbox (`.ipa`).

### 1. Prerequisites
- **Linux or macOS** build host with [Theos](https://theos.dev/) installed (`$THEOS` configured, or installed in `~/theos`, `/opt/theos`, or `/usr/local/theos`).
- A **32-bit iPhoneOS SDK** placed in `$THEOS/sdks/` (recommended: `iPhoneOS6.1.sdk`).
  - *Note:* Official Apple SDKs from iOS 11+ removed 32-bit `armv7`/`armv7s` stubs.
- **Python 3** (used to extract `.apk` archives and convert UI, audio, and mission assets).
- **ldid** (included with standard Theos setups) for pseudo-signing with `entitlements.plist`.
- A legally obtained PC copy of **Air Strike 3D** containing `AirStrike3D.exe` (or `AirStrike.exe`) and its `.apk` archive files.

### 2. Automated Build (Recommended)
Run the all-in-one build script from the repository root:

```bash
chmod +x scripts/build_ios6_deb.sh
./scripts/build_ios6_deb.sh /path/to/AirStrike3D
```

The script performs five steps:
1. Detects your Theos installation and selects the best 32-bit iPhoneOS SDK.
2. Clones `engine/` and `tools/` from the upstream S60v3 port if not already present.
3. Applies iOS 6 patches to `engine/aw.h`, `engine/game.c`, and `engine/ents.c`.
4. Detects `AirStrike3D.exe`, extracts `.apk` archives into `extracted/`, and converts assets into `data/`.
   - If `./data` is already unpacked (`mission1.awl`, `missions.txt`, and `ui.dat` exist), extraction and conversion are **skipped automatically**.
   - If `./extracted` already has files, `.apk` unpacking is skipped and existing files are reused.
   - To force a clean re-extraction, run: `AS_FORCE_EXTRACT=1 ./scripts/build_ios6_deb.sh /path/to/AirStrike3D`.
5. Builds a **release** Debian package using `make package FINALPACKAGE=1` into `./packages/`.

### 3. Manual Build Commands
If `engine/`, `tools/`, and `data/` are already prepared:

```bash
export THEOS=~/theos

# Build release .deb package (outputs to ./packages/)
make package FINALPACKAGE=1

# Or stage an .ipa package (outputs to ./build/)
./scripts/build_ipa.sh ipa
```

### 4. Installing on Device
- **Via SSH / Terminal (`.deb`):**
  ```bash
  scp packages/*.deb root@<device-ip>:/tmp/
  ssh root@<device-ip> "dpkg -i /tmp/*.deb && uicache"
  ```
- **On-device file manager:** Copy the `.deb` from `packages/` to your device and install it with **Filza**, **iFile**,  **Cydia**,or **Melder**.
- **Save data location:** Mutable saves (`progress.dat`, `settings.dat`, `scores.dat`) are stored inside the app's writable `Documents` directory, keeping the `.app` bundle read-only safe.

---

## Controls

- **Left Thumbstick:** Drag anywhere on the left half of the screen to steer (visual ring with directional arrows).
- **`FIRE`:** Fire primary weapon / confirm menu selection.
- **`MSL`:** Launch missile.
- **`AUTO`:** Toggle autofire.
- **`BACK`:** Pause during gameplay, return in sub-menus, or exit from the main menu.
- **Exiting the App:** Selecting **Exit** (or pressing `BACK`) on the main menu triggers `g_want_exit`, shuts down audio and OpenGL ES cleanly, and closes the app back to SpringBoard.

---

## Repository Hygiene

The included `.gitignore` excludes Theos build artifacts (`.theos/`, `packages/`, `build/`, `*.deb`, `*.ipa`), extracted/converted game data (`extracted/`, `data/`), proprietary executables/archives (`*.exe`, `*.apk`), runtime save files, and local caches. Keep proprietary game files out of version control.

---

## AI Assistance Disclaimer

This project was developed with assistance from AI tools, including:

- Gemini by Google

AI tools were used to assist with code development, debugging, compatibility fixes, build configuration, and documentation.

All generated or suggested changes are subject to human review, testing, and verification. AI assistance does not imply endorsement by Google.


---

## License & Credits

- **Port Wrapper, Build Scripts & Upstream Engine Source:** Licensed under the **GNU General Public License v3.0 or later (`GPL-3.0-or-later`)**. See the included `LICENSE` file for full terms.
- **Upstream Base Port:** Derived from [Air-Strike-3D-native-port-for-S60v3-FP2](https://github.com/dafidzparkerz/Air-Strike-3D-native-port-for-S60v3-FP2) by **dafidzparkerz**.
- **Original Game & Assets:** *Air Strike 3D* and all associated artwork, audio, levels, and trademarks belong to **Divo Games**. No copyrighted game assets are distributed with this project.
