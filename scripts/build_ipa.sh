#!/usr/bin/env bash
set -euo pipefail

APP_NAME="AirStrike3D"
BUNDLE_ID="com.divogames.airstrike3d"
MIN_IOS="6.0"
PREFERRED_SDK="6.1"
WANT_ARCHS="armv7 armv7s"
PACKAGE_MODE="${1:-ipa}" # "ipa" or "deb"

echo "==> Air Strike 3D iOS ${MIN_IOS} Builder [${APP_NAME} · ${BUNDLE_ID}]"

# 1. Detect Theos installation
detect_theos() {
  local candidates=()
  if [ -n "${THEOS:-}" ]; then
    candidates+=("${THEOS}")
  fi
  candidates+=(
    "${HOME}/theos"
    "/opt/theos"
    "/usr/local/theos"
    "/var/theos"
    "$(pwd)/theos"
  )
  for dir in "${candidates[@]}"; do
    if [ -f "${dir}/makefiles/common.mk" ]; then
      export THEOS="${dir}"
      return 0
    fi
  done
  return 1
}

if ! detect_theos; then
  echo "Error: Could not find a valid Theos installation." >&2
  echo "Checked: \$THEOS, ~/theos, /opt/theos, /usr/local/theos, /var/theos" >&2
  echo "Install Theos or run: export THEOS=/path/to/theos" >&2
  exit 1
fi
echo "    THEOS      : ${THEOS}"

# 2. Detect iPhoneOS SDKs in $THEOS/sdks (or Xcode platform SDKs on macOS)
SDK_SEARCH_DIRS=("${THEOS}/sdks")
if [ "$(uname -s)" = "Darwin" ]; then
  XCODE_SDKS="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs"
  if [ -d "${XCODE_SDKS}" ]; then
    SDK_SEARCH_DIRS+=("${XCODE_SDKS}")
  fi
fi

AVAILABLE_SDKS=()
for sdir in "${SDK_SEARCH_DIRS[@]}"; do
  [ -d "${sdir}" ] || continue
  for sdk_path in "${sdir}"/iPhoneOS*.sdk; do
    [ -d "${sdk_path}" ] || continue
    AVAILABLE_SDKS+=("${sdk_path}")
  done
done

if [ ${#AVAILABLE_SDKS[@]} -eq 0 ]; then
  echo "Error: No iPhoneOS*.sdk found in ${THEOS}/sdks" >&2
  echo "Place an iOS 6–10.3 SDK (with armv7 support) inside ${THEOS}/sdks/ (e.g. iPhoneOS6.1.sdk or iPhoneOS9.3.sdk)." >&2
  exit 1
fi

extract_sdk_ver() {
  local base
  base="$(basename "$1")"
  base="${base#iPhoneOS}"
  base="${base%.sdk}"
  echo "$base"
}

SELECTED_SDK_PATH=""
SELECTED_SDK_VER=""

# Prefer exact match for configured SDK version first
for sdk_path in "${AVAILABLE_SDKS[@]}"; do
  ver="$(extract_sdk_ver "${sdk_path}")"
  if [ "${ver}" = "${PREFERRED_SDK}" ]; then
    SELECTED_SDK_PATH="${sdk_path}"
    SELECTED_SDK_VER="${ver}"
    break
  fi
done

# Fallback: pick lowest 32-bit-capable SDK (< 11.0), else first available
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

# Verify 32-bit SDK compatibility (iOS 11+ SDKs removed armv7/armv7s slices)
SDK_MAJOR="${SELECTED_SDK_VER%%.*}"
if [ -n "${SDK_MAJOR}" ] && [ "${SDK_MAJOR}" -ge 11 ] 2>/dev/null; then
  echo "Warning: Detected iPhoneOS${SELECTED_SDK_VER}.sdk (>= 11.0), which drops 32-bit armv7 stubs in Apple's official SDKs." >&2
  echo "         For 32-bit iOS ${MIN_IOS}, use an iPhoneOS6.0–10.3 SDK in ${THEOS}/sdks/." >&2
fi

# Ensure symlink exists in $THEOS/sdks if discovered in Xcode.app
if [ ! -d "${THEOS}/sdks/iPhoneOS${SELECTED_SDK_VER}.sdk" ]; then
  mkdir -p "${THEOS}/sdks"
  ln -s "${SELECTED_SDK_PATH}" "${THEOS}/sdks/iPhoneOS${SELECTED_SDK_VER}.sdk"
fi

echo "    SDK        : iPhoneOS${SELECTED_SDK_VER}.sdk (${SELECTED_SDK_PATH})"
echo "    Target     : iphone:clang:${SELECTED_SDK_VER}:${MIN_IOS} [${WANT_ARCHS}]"

# 3. Verify compiler & signing tools
if ! command -v make >/dev/null 2>&1; then
  echo "Error: 'make' not found in PATH." >&2
  exit 1
fi

LDID_BIN="$(command -v ldid || true)"
if [ -z "${LDID_BIN}" ] && [ -x "${THEOS}/bin/ldid" ]; then
  LDID_BIN="${THEOS}/bin/ldid"
fi
echo "    ldid       : ${LDID_BIN:-not found (binary will stay unsigned)}"

if [ ! -d "data" ]; then
  echo "Warning: ./data directory not found. Run tools/apk.py + tools/convert*.py first to bundle game assets."
fi

# 4. Build via Theos
THEOS_TARGET="iphone:clang:${SELECTED_SDK_VER}:${MIN_IOS}"
make clean
if [ "${PACKAGE_MODE}" = "deb" ]; then
  make package FINALPACKAGE=1 TARGET="${THEOS_TARGET}" ARCHS="${WANT_ARCHS}"
  echo "==> Debian package ready in ./packages/"
  exit 0
fi

make stage FINALPACKAGE=1 TARGET="${THEOS_TARGET}" ARCHS="${WANT_ARCHS}"

STAGED_APP=".theos/_/Applications/${APP_NAME}.app"
if [ ! -d "${STAGED_APP}" ]; then
  STAGED_APP=$(find .theos -name "${APP_NAME}.app" -type d | head -n 1)
fi

if [ -z "${STAGED_APP}" ] || [ ! -d "${STAGED_APP}" ]; then
  echo "Error: Staged .app bundle not found in .theos/" >&2
  exit 1
fi

rm -rf build/Payload
mkdir -p build/Payload
cp -R "${STAGED_APP}" "build/Payload/${APP_NAME}.app"

if [ -n "${LDID_BIN}" ]; then
  "${LDID_BIN}" -Sentitlements.plist "build/Payload/${APP_NAME}.app/${APP_NAME}"
fi

pushd build >/dev/null
zip -qr "${APP_NAME}-iOS${MIN_IOS}-${WANT_ARCHS// /_}.ipa" Payload
popd >/dev/null

echo "==> IPA ready: build/${APP_NAME}-iOS${MIN_IOS}-${WANT_ARCHS// /_}.ipa"
