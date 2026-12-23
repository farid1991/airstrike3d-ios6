#!/usr/bin/env bash
set -euo pipefail

# Air Strike 3D — 32-bit iOS 6.0 All-in-One Theos .deb Builder
# Usage: ./scripts/build_ios6_deb.sh [/path/to/AirStrike3D_or_exe]
#   Default: assets are NOT bundled. A game path still converts them into ./data.
#   ALLOW_DATA=1 ./scripts/build_ios6_deb.sh [path]  bundles ./data in the .deb

UPSTREAM_REPO="https://github.com/dafidzparkerz/Air-Strike-3D-native-port-for-S60v3-FP2.git"
APP_NAME="AirStrike3D"
BUNDLE_ID="com.divogames.airstrike3d"
MIN_IOS="6.0"
PREFERRED_SDK="6.1"
WANT_ARCHS="armv7 armv7s"
GAME_HINT="${1:-${AS_GAME_DIR:-}}"
export ALLOW_DATA="${ALLOW_DATA:-0}"

# Resolve the game path before switching to the repository root
if [ -n "${GAME_HINT}" ]; then
  if [ ! -e "${GAME_HINT}" ]; then
    echo "Error: game path not found: ${GAME_HINT}" >&2
    exit 1
  fi
  GAME_HINT="$(realpath "${GAME_HINT}")"
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "============================================================"
echo " Air Strike 3D · 32-bit iOS ${MIN_IOS} Theos Builder (${BUNDLE_ID})"
echo " Target: ${WANT_ARCHS} · Framebuffer: 568x320 · GLES: 2.0"
echo "============================================================"

# ------------------------------------------------------------------
# 1. Theos and iPhoneOS SDK detection
# ------------------------------------------------------------------
detect_theos() {
  local candidates=()
  [ -n "${THEOS:-}" ] && candidates+=("${THEOS}")
  candidates+=("${HOME}/theos" "/opt/theos" "/usr/local/theos" "/var/theos" "$(pwd)/theos")
  for dir in "${candidates[@]}"; do
    if [ -f "${dir}/makefiles/common.mk" ]; then
      export THEOS="${dir}"
      return 0
    fi
  done
  return 1
}

if ! detect_theos; then
  echo "Error: Theos not found. Checked \$THEOS, ~/theos, /opt/theos, /usr/local/theos, /var/theos." >&2
  echo "Set THEOS=/path/to/theos and retry." >&2
  exit 1
fi
echo "[1/5] Theos detected: ${THEOS}"

SDK_SEARCH_DIRS=("${THEOS}/sdks")
if [ "$(uname -s)" = "Darwin" ]; then
  XCODE_SDKS="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs"
  [ -d "${XCODE_SDKS}" ] && SDK_SEARCH_DIRS+=("${XCODE_SDKS}")
fi

AVAILABLE_SDKS=()
for sdir in "${SDK_SEARCH_DIRS[@]}"; do
  [ -d "${sdir}" ] || continue
  for sdk_path in "${sdir}"/iPhoneOS*.sdk; do
    [ -d "${sdk_path}" ] && AVAILABLE_SDKS+=("${sdk_path}")
  done
done

if [ ${#AVAILABLE_SDKS[@]} -eq 0 ]; then
  echo "Error: No iPhoneOS*.sdk found inside ${THEOS}/sdks." >&2
  exit 1
fi

extract_sdk_ver() {
  local b
  b="$(basename "$1")"
  b="${b#iPhoneOS}"
  echo "${b%.sdk}"
}

SELECTED_SDK_PATH=""
SELECTED_SDK_VER=""
for sdk_path in "${AVAILABLE_SDKS[@]}"; do
  ver="$(extract_sdk_ver "${sdk_path}")"
  if [ "${ver}" = "${PREFERRED_SDK}" ]; then
    SELECTED_SDK_PATH="${sdk_path}"
    SELECTED_SDK_VER="${ver}"
    break
  fi
done

if [ -z "${SELECTED_SDK_PATH}" ]; then
  for sdk_path in "${AVAILABLE_SDKS[@]}"; do
    ver="$(extract_sdk_ver "${sdk_path}")"
    major="${ver%%.*}"
    if [ -n "${major}" ] && [ "${major}" -lt 11 ] 2>/dev/null; then
      SELECTED_SDK_PATH="${sdk_path}"
      SELECTED_SDK_VER="${ver}"
      break
    fi
  done
fi

if [ -z "${SELECTED_SDK_PATH}" ]; then
  SELECTED_SDK_PATH="${AVAILABLE_SDKS[0]}"
  SELECTED_SDK_VER="$(extract_sdk_ver "${SELECTED_SDK_PATH}")"
fi

SDK_MAJOR="${SELECTED_SDK_VER%%.*}"
if [ -n "${SDK_MAJOR}" ] && [ "${SDK_MAJOR}" -ge 11 ] 2>/dev/null; then
  echo "      Warning: iPhoneOS${SELECTED_SDK_VER}.sdk (>= 11) drops 32-bit armv7 stubs in official Apple SDKs." >&2
fi

if [ ! -d "${THEOS}/sdks/iPhoneOS${SELECTED_SDK_VER}.sdk" ]; then
  mkdir -p "${THEOS}/sdks"
  ln -s "${SELECTED_SDK_PATH}" "${THEOS}/sdks/iPhoneOS${SELECTED_SDK_VER}.sdk"
fi
echo "      SDK selected  : iPhoneOS${SELECTED_SDK_VER}.sdk (${SELECTED_SDK_PATH})"

# ------------------------------------------------------------------
# 2. Clone upstream base port
# ------------------------------------------------------------------
if [ ! -d "engine" ] || [ ! -d "tools" ]; then
  echo "[2/5] Cloning upstream base port from ${UPSTREAM_REPO}..."
  rm -rf .upstream_clone
  git clone --depth 1 "${UPSTREAM_REPO}" .upstream_clone
  cp -R .upstream_clone/engine ./engine
  cp -R .upstream_clone/tools ./tools
  [ -f .upstream_clone/LICENSE ] && cp .upstream_clone/LICENSE ./LICENSE
  rm -rf .upstream_clone
else
  echo "[2/5] Upstream engine/ and tools/ already present; skipping clone."
fi

# ------------------------------------------------------------------
# 3. Patch needed C engine files for iOS 6 sandbox & Mach clock
# ------------------------------------------------------------------
echo "[3/5] Patching engine/aw.h, engine/game.c, and engine/ents.c for iOS 6..."
python3 - <<'PYEOF'
from pathlib import Path
import re

aw_h = Path("engine/aw.h")
txt = aw_h.read_text()
if "AS_SCR_W" not in txt:
    txt = txt.replace(
        "#define SCR_W 320\n#define SCR_H 240",
        "#ifdef AS_SCR_W\n#define SCR_W AS_SCR_W\n#else\n#define SCR_W 320\n#endif\n#ifdef AS_SCR_H\n#define SCR_H AS_SCR_H\n#else\n#define SCR_H 240\n#endif",
    )
    aw_h.write_text(txt)

game_c = Path("engine/game.c")
gc = game_c.read_text()
if "hb_savedir" not in gc:
    gc = gc.replace(
        "#ifdef __SYMBIAN32__\ndouble hb_now(void);",
        "#if defined(__SYMBIAN32__) || defined(__APPLE__)\ndouble hb_now(void);",
    )
    gc = gc.replace(
        "static char g_datadir[256];",
        "static char g_datadir[256];\nstatic char g_savedir[512];\n#ifdef __APPLE__\nconst char *hb_savedir(void);\n#endif",
    )
    gc = gc.replace(
        "strncpy(g_datadir, datadir, 255);",
        "strncpy(g_datadir, datadir, 255);\n#ifdef __APPLE__\n    strncpy(g_savedir, hb_savedir(), sizeof(g_savedir) - 1);\n#else\n    strncpy(g_savedir, datadir, sizeof(g_savedir) - 1);\n#endif",
    )
    gc = re.sub(r'sprintf\(p, "%s/(progress|settings|scores)\.dat", g_datadir\);', r'sprintf(p, "%s/\1.dat", g_savedir);', gc)
    gc = gc.replace("char p[300]; FILE *f;", "char p[600]; FILE *f;")
    gc = gc.replace(
        "void game_render(u16 *fb, int pitch)\n{\n    char buf[64]; int i;",
        "void game_render(u16 *fb, int pitch)\n{\n    char buf[64]; int i;\n    const int ox = (SCR_W - 320) / 2, oy = (SCR_H - 240) / 2;",
    )
    gc = gc.replace("draw_menu(menu_main, 5, 58);", "draw_menu(menu_main, 5, oy + 58);")
    gc = gc.replace("ui_blit_center(t, 8, UI_ADD, 32);", "ui_blit_center(t, oy + 8, UI_ADD, 32);")
    gc = gc.replace('r_text(110, 20, "AIR STRIKE 3D", 0xf800);', 'r_text(ox + 110, oy + 20, "AIR STRIKE 3D", 0xf800);')
    gc = gc.replace("202, buf, g_sel == 0", "oy + 202, buf, g_sel == 0")
    gc = gc.replace("214, nm, 0xc618", "oy + 214, nm, 0xc618")
    gc = gc.replace("ui_blit_center(t, 62, UI_ALPHA, 32);", "ui_blit_center(t, oy + 62, UI_ALPHA, 32);")
    gc = gc.replace("int y = 92 + i * 19", "int y = oy + 92 + i * 19")
    gc = gc.replace("r_text(56, y, lab[i], c);", "r_text(ox + 56, y, lab[i], c);")
    gc = gc.replace('r_text(200, y, on ? "ON" : "OFF"', 'r_text(ox + 200, y, on ? "ON" : "OFF"')
    gc = gc.replace("r_text(176, y, buf, c);", "r_text(ox + 176, y, buf, c);")
    gc = gc.replace("r_text(186 + k * 7, y,", "r_text(ox + 186 + k * 7, y,")
    gc = gc.replace("r_text(258, y, buf, c);", "r_text(ox + 258, y, buf, c);")
    gc = gc.replace("110 + i * 16, buf,", "oy + 110 + i * 16, buf,")
    gc = gc.replace("r_text(40, 62 + i * 13, txt[i],", "r_text(ox + 40, oy + 62 + i * 13, txt[i],")
    gc = gc.replace('r_text(100, 116, "AIR STRIKE 3D", 0xffff);', 'r_text(ox + 100, oy + 116, "AIR STRIKE 3D", 0xffff);')
    gc = gc.replace('r_text(130, 116, "LOADING", 0xffff);', 'r_text(ox + 130, oy + 116, "LOADING", 0xffff);')
    gc = gc.replace("r_text(SCR_W / 2 - (int)strlen(nm) * 3, 100, nm, 0xffe0);", "r_text(SCR_W / 2 - (int)strlen(nm) * 3, oy + 100, nm, 0xffe0);")
    gc = gc.replace("draw_menu(menu_pause, 2, 90);", "draw_menu(menu_pause, 2, oy + 90);")
    game_c.write_text(gc)

ents_c = Path("engine/ents.c")
ec = ents_c.read_text()
if "AS_MAX_PART" not in ec:
    ec = ec.replace(
        "#ifdef __SYMBIAN32__\n#define MAX_PART 300\nstatic const float g_ps_density = 0.5f;",
        "#if defined(AS_MAX_PART) && defined(AS_PS_DENSITY)\n#define MAX_PART AS_MAX_PART\nstatic const float g_ps_density = AS_PS_DENSITY;\n#elif defined(__SYMBIAN32__)\n#define MAX_PART 300\nstatic const float g_ps_density = 0.5f;",
    )
    ents_c.write_text(ec)
PYEOF

# ------------------------------------------------------------------
# 4. Detect original executable for asset extraction (skip if unpacked)
# ------------------------------------------------------------------
data_ready() {
  [ -s data/mission1.awl ] && [ -s data/missions.txt ] && [ -s data/ui.dat ]
}
DATA_READY=0
if data_ready; then
  DATA_READY=1
fi

if [ "${ALLOW_DATA}" != "1" ] && [ -z "${GAME_HINT}" ]; then
  echo "[4/5] ALLOW_DATA=0; building without game assets."
elif [ "${DATA_READY}" -eq 1 ] && [ "${AS_FORCE_EXTRACT:-0}" != "1" ]; then
  echo "[4/5] ./data is already unpacked; skipping extraction and conversion."
else
  echo "[4/5] Detecting original Air Strike 3D executable..."
  GAME_EXE=""
  GAME_DIR=""

  if [ -n "${GAME_HINT}" ]; then
    if [ -f "${GAME_HINT}" ]; then
      GAME_EXE="${GAME_HINT}"
      GAME_DIR="$(dirname "${GAME_HINT}")"
    elif [ -d "${GAME_HINT}" ]; then
      GAME_EXE="$(find "${GAME_HINT}" -maxdepth 2 -iname 'AirStrike3D.exe' -o -iname 'AirStrike.exe' | head -n 1 || true)"
      [ -n "${GAME_EXE}" ] && GAME_DIR="$(dirname "${GAME_EXE}")"
    fi
  fi

  if [ -z "${GAME_EXE}" ]; then
    SEARCH_ROOTS=(
      "."
      "./game"
      "./AirStrike3D"
      "${HOME}/AirStrike3D"
      "${HOME}/Games/AirStrike3D"
      "${HOME}/Downloads"
      "${HOME}/.wine/drive_c"
    )
    for root in "${SEARCH_ROOTS[@]}"; do
      [ -d "${root}" ] || continue
      found="$(find "${root}" -maxdepth 4 \( -iname 'AirStrike3D.exe' -o -iname 'AirStrike.exe' \) 2>/dev/null | head -n 1 || true)"
      if [ -n "${found}" ]; then
        GAME_EXE="${found}"
        GAME_DIR="$(dirname "${found}")"
        break
      fi
    done
  fi

  if [ -n "${GAME_EXE}" ]; then
    echo "      Found executable: ${GAME_EXE}"
    if [ "${AS_FORCE_EXTRACT:-0}" = "1" ]; then
      rm -rf extracted data
    fi
    mkdir -p extracted

    if [ -n "$(ls -A extracted 2>/dev/null)" ]; then
      echo "      ./extracted already unpacked; skipping .apk extraction."
    else
      shopt -s nullglob
      PAKS=("${GAME_DIR}"/*.apk "${GAME_DIR}"/*.APK "${GAME_DIR}"/data/*.apk "${GAME_DIR}"/data/*.APK)
      shopt -u nullglob
      if [ ${#PAKS[@]} -eq 0 ]; then
        echo "Error: Found ${GAME_EXE} in ${GAME_DIR}, but no .apk archives were found alongside it." >&2
        exit 1
      fi
      echo "      Extracting ${#PAKS[@]} .apk archive(s)..."
      python3 tools/apk.py extracted "${PAKS[@]}"
    fi
    mkdir -p data

    if [ "$(basename "${GAME_EXE}")" != "AirStrike3D.exe" ] && [ ! -f "${GAME_DIR}/AirStrike3D.exe" ]; then
      mkdir -p .game_tmp
      cp "${GAME_EXE}" ".game_tmp/AirStrike3D.exe"
      python3 tools/convert_ui.py ".game_tmp" extracted data/ui.dat
      rm -rf .game_tmp
    else
      python3 tools/convert_ui.py "${GAME_DIR}" extracted data/ui.dat
    fi

    python3 tools/convert_sound.py extracted data

    python3 - <<'PYEOF'
import os, sys, subprocess
sys.path.insert(0, "tools")
import convert
ms = convert.load_missions("extracted")
names = []
count = min(20, len(ms))
for i in range(count):
    n = i + 1
    subprocess.run([sys.executable, "tools/convert.py", "extracted", str(i), f"data/mission{n}.awl"], check=True)
    subprocess.run([sys.executable, "tools/convert_objs.py", "extracted", str(i), f"data/mission{n}.awo"], check=True)
    raw_name = ms[i].get("name") or ms[i].get("title") or [f"Mission {n}"]
    nm = raw_name[0] if isinstance(raw_name, list) and raw_name else str(raw_name)
    names.append(nm)
with open("data/missions.txt", "w") as f:
    for nm in names:
        f.write(nm + "\n")
print(f"Converted {count} missions into data/")
PYEOF
  fi

  if ! data_ready; then
    echo "Error: game assets in ./data are missing or incomplete." >&2
    if [ -z "${GAME_EXE}" ]; then
      echo "       AirStrike3D.exe was not found. Pass the game folder:" >&2
      echo "       ./scripts/build_ios6_deb.sh /path/to/AirStrike3D" >&2
    else
      echo "       Conversion did not produce all files. Retry with AS_FORCE_EXTRACT=1." >&2
    fi
    exit 1
  fi
fi

# ------------------------------------------------------------------
# 5. Build .deb package via Theos
# ------------------------------------------------------------------
echo "[5/5] Building .deb package with Theos..."
THEOS_TARGET="iphone:clang:${SELECTED_SDK_VER}:${MIN_IOS}"
make clean
make package FINALPACKAGE=1 TARGET="${THEOS_TARGET}" ARCHS="${WANT_ARCHS}"

DEB_FILE="$(ls -t packages/*.deb 2>/dev/null | head -n 1 || true)"
if [ -n "${DEB_FILE}" ]; then
  echo "==> Build complete: ${DEB_FILE}"
  if command -v dpkg-deb >/dev/null 2>&1; then
    dpkg-deb -I "${DEB_FILE}" || true
  fi
else
  echo "==> make package finished; inspect ./packages/ for output."
fi
