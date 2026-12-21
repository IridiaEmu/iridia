#!/usr/bin/env bash
# Builds the 3DS core (Azahar, interpreter only, no JIT) for iOS as build/xcframework/IridiaCtrCore.xcframework.
#   Externals/Azahar/ios/build_core.sh [iphoneos|iphonesimulator|all]      (default: all)
# The framework exports only the bridge classes (CtrBridge, CtrTitle, CtrPerf). MoltenVK is not linked: the core loads
# the MoltenVK.framework the app already embeds.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
AZ="$(cd "$HERE/.." && pwd)"
ROOT="$(cd "$AZ/../.." && pwd)"
OUT="${CTR_OUT:-$ROOT/build/xcframework}"
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
MIN_IOS=26.0
TARGETS="iridia_ios"

build_platform() {
  local p="$1"
  local bd="$AZ/build-$p"
  local sysroot=(); [[ $p == iphonesimulator ]] && sysroot=(-DCMAKE_OSX_SYSROOT=iphonesimulator)
  cmake -S "$AZ" -B "$bd" -G Ninja -DCMAKE_SYSTEM_NAME=iOS ${sysroot[@]+"${sysroot[@]}"} \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=$MIN_IOS -DCMAKE_BUILD_TYPE=Release \
    -DENABLE_JIT=OFF -DENABLE_QT=OFF -DENABLE_SDL2=OFF -DENABLE_TESTS=OFF -DENABLE_WEB_SERVICE=OFF -DENABLE_ROOM=OFF \
    -DENABLE_CUBEB=OFF -DENABLE_OPENAL=OFF -DENABLE_LIBUSB=OFF -DENABLE_SCRIPTING=OFF -DENABLE_GDBSTUB=OFF \
    -DENABLE_DISCORD_RPC=OFF -DENABLE_LIBRETRO=OFF -DENABLE_IRIDIA_HEADLESS=OFF -DENABLE_VULKAN=ON -DENABLE_OPENGL=OFF \
    -DENABLE_SOFTWARE_RENDERER=ON -DENABLE_MICROPROFILE=OFF -DENABLE_DEVELOPER_OPTIONS=OFF -DCITRA_WARNINGS_AS_ERRORS=OFF \
    > "$bd.configure.log" 2>&1 || { tail -40 "$bd.configure.log"; exit 1; }
  cmake --build "$bd" --target $TARGETS > "$bd.build.log" 2>&1 || { grep -E "error:|Error" "$bd.build.log" | head -30; exit 1; }

  local fw="$bd/fw/IridiaCtrCore.framework"
  mkdir -p "$fw/Headers" "$fw/Modules"
  local sdk; sdk="$(xcrun --sdk "$p" --show-sdk-path)"
  local target; [[ $p == iphoneos ]] && target="arm64-apple-ios$MIN_IOS" || target="arm64-apple-ios$MIN_IOS-simulator"
  local libs; libs=$(find "$bd" -name "*.a" -not -path "*/fw/*" | sort)
  local args=(-Wl,-force_load,"$bd/src/iridia_ios/libiridia_ios.a")
  for l in $libs; do [[ $l == */libiridia_ios.a ]] || args+=("$l"); done
  printf '%s\n' '_OBJC_CLASS_$_CtrBridge' '_OBJC_METACLASS_$_CtrBridge' '_OBJC_CLASS_$_CtrTitle' \
    '_OBJC_METACLASS_$_CtrTitle' '_OBJC_CLASS_$_CtrPerf' '_OBJC_METACLASS_$_CtrPerf' > "$bd/exports.txt"
  xcrun clang++ -target "$target" -isysroot "$sdk" -dynamiclib -O3 \
    -install_name @rpath/IridiaCtrCore.framework/IridiaCtrCore \
    -Wl,-exported_symbols_list,"$bd/exports.txt" -Wl,-dead_strip "${args[@]}" \
    -framework Foundation -framework QuartzCore -framework Metal -framework AudioToolbox -framework AVFoundation \
    -framework IOSurface -framework UIKit -framework CoreGraphics -lc++ -lz -o "$fw/IridiaCtrCore"
  xcrun dsymutil "$fw/IridiaCtrCore" -o "$bd/fw/IridiaCtrCore.framework.dSYM" >/dev/null 2>&1 || true
  xcrun strip -x "$fw/IridiaCtrCore"
  cp "$AZ/src/iridia_ios/CtrBridge.h" "$fw/Headers/"
  printf '#import <IridiaCtrCore/CtrBridge.h>\n' > "$fw/Headers/IridiaCtrCore.h"
  printf 'framework module IridiaCtrCore {\n  umbrella header "IridiaCtrCore.h"\n  export *\n  module * { export * }\n}\n' \
    > "$fw/Modules/module.modulemap"
  local plat; [[ $p == iphoneos ]] && plat=iPhoneOS || plat=iPhoneSimulator
  cat > "$fw/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleExecutable</key><string>IridiaCtrCore</string>
	<key>CFBundleIdentifier</key><string>app.iridia.ctrcore</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>IridiaCtrCore</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>CFBundleSupportedPlatforms</key><array><string>$plat</string></array>
	<key>MinimumOSVersion</key><string>$MIN_IOS</string>
</dict>
</plist>
PLIST
  local hits; hits=$(nm "$fw/IridiaCtrCore" 2>/dev/null | grep -ciE "dynarmic|oaknut|xbyak|MAP_JIT" || true)
  [[ $hits == 0 ]] || { echo "JIT symbols found ($hits)"; exit 1; }
  echo "no-JIT check PASS ($p)"
}

WHAT="${1:-all}"
case "$WHAT" in
  iphoneos|iphonesimulator) build_platform "$WHAT" ;;
  all) build_platform iphoneos; build_platform iphonesimulator ;;
  *) echo "usage: $0 [iphoneos|iphonesimulator|all]" >&2; exit 2 ;;
esac

mkdir -p "$OUT" "$ROOT/.trash"
fws=()
for p in iphoneos iphonesimulator; do
  [[ -d "$AZ/build-$p/fw/IridiaCtrCore.framework" ]] && fws+=(-framework "$AZ/build-$p/fw/IridiaCtrCore.framework")
done
[[ -d "$OUT/IridiaCtrCore.xcframework" ]] && mv "$OUT/IridiaCtrCore.xcframework" "$ROOT/.trash/IridiaCtrCore.xcframework.$(date +%s)"
xcodebuild -create-xcframework "${fws[@]}" -output "$OUT/IridiaCtrCore.xcframework" >/dev/null
echo "built $OUT/IridiaCtrCore.xcframework"
