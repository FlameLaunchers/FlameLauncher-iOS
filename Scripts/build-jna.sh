#!/bin/bash
#
# JNA 의 네이티브(libjnidispatch)를 iOS(arm64)용으로 빌드한다.
#
# ── 왜 필요한가 ──────────────────────────────────────────────────────────────
# 마인크래프트 26.4 부터 `NativeLibrariesBootstrap.loadJNA()` 가 부팅 첫 단계에서 JNA 를
# **무조건** 연다. JNA jar 에는 macOS 용만 들어 있어서 iOS 에서는 부팅이 거기서 끝난다:
#
#     Description: Loading JNA
#     UnsatisfiedLinkError: … incompatible platform (have 'macOS', need 'iOS')
#
# GameLauncher 가 26.4 이상에만 `-Djna.boot.library.path=…/Frameworks` 를 줘서 이걸 연다.
#
# ⚠️ 네이티브 API 버전(JNA_NATIVE)이 게임이 쓰는 JNA 의 `Version.VERSION_NATIVE` 와 맞아야 한다.
#    26.4 / 26.4.1 의 5.19.1-mojang 은 7.0.4 다. 안 맞으면 JNA 가 스스로 Error 를 던진다.
#
# 산출물: Runtime/Frameworks/libjnidispatch.dylib
set -euo pipefail

JNA_REF="5.19.1"
JNA_NATIVE="7.0.4"
FFI_VERSION="3.4.4"   # JNA 5.19.1 이 품고 있는 libffi 와 같은 버전
FFI_SHA256="d66c56ad259a82cf2a9dfc408b32bf5da52371500b84745f7fb8b645712df676"
MIN_IOS="17.0"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/Runtime/Frameworks/libjnidispatch.dylib"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ -z "${JAVA_HOME:-}" ]; then
  for c in /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home "$(/usr/libexec/java_home 2>/dev/null || true)"; do
    [ -x "$c/bin/javac" ] && { JAVA_HOME="$c"; break; }
  done
fi
[ -x "${JAVA_HOME:-}/bin/javac" ] || { echo "JDK 가 필요합니다: brew install openjdk@17"; exit 1; }

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CLANG="$(xcrun --sdk iphoneos -f clang) -target arm64-apple-ios$MIN_IOS -isysroot $SDK"

echo "▸ JNA $JNA_REF · libffi $FFI_VERSION 받는 중…"
git clone -q --depth 1 --branch "$JNA_REF" https://github.com/java-native-access/jna.git "$WORK/jna" 2>/dev/null
curl -sSL --fail --retry 3 -o "$WORK/ffi.tgz" \
  "https://github.com/libffi/libffi/releases/download/v$FFI_VERSION/libffi-$FFI_VERSION.tar.gz"
echo "$FFI_SHA256  $WORK/ffi.tgz" | shasum -a 256 -c - >/dev/null || { echo "libffi 체크섬이 다릅니다"; exit 1; }
mkdir -p "$WORK/ffi/build"
tar xzf "$WORK/ffi.tgz" -C "$WORK/ffi" --strip-components 1
# 3.4.4 원본은 요즘 clang 에서 "invalid CFI advance_loc expression" 으로 깨진다.
# JNA 저장소의 사본에는 고친 파일이 있다.
cp "$WORK/jna/native/libffi/src/aarch64/sysv.S" "$WORK/ffi/src/aarch64/sysv.S"

echo "▸ libffi 빌드"
( cd "$WORK/ffi/build"
  ../configure --host=aarch64-apple-darwin --disable-shared --enable-static --with-pic --disable-docs \
    CC="$CLANG" CFLAGS="-O2" >configure.log 2>&1 || { tail -20 configure.log; exit 1; }
  make -j"$(sysctl -n hw.ncpu)" >make.log 2>&1 || { tail -20 make.log; exit 1; } )
FFI_LIB="$(find "$WORK/ffi/build" -name libffi.a -print -quit)"

echo "▸ libjnidispatch 빌드 (arm64, iOS $MIN_IOS+)"
"$JAVA_HOME/bin/javac" -nowarn -h "$WORK/headers" -d "$WORK/classes" \
  -sourcepath "$WORK/jna/src" "$WORK/jna/src/com/sun/jna/Native.java" 2>/dev/null
mkdir -p "$(dirname "$OUT")"
# 정의는 JNA 의 native/Makefile 에서 darwin 이 쓰는 것과 같다.
$CLANG -O2 -fPIC -dynamiclib \
  -D_REENTRANT -DTARGET_RT_MAC_CFM=0 -DFFI_MMAP_EXEC_WRIT -DNO_JAWT -DHAVE_PROTECTION \
  -DJNA_JNI_VERSION="\"$JNA_NATIVE\"" -DCHECKSUM='"flame-ios"' \
  -I "$WORK/headers" -I "$WORK/jna/native" -I "$WORK/ffi/build/include" \
  -I "$JAVA_HOME/include" -I "$JAVA_HOME/include/darwin" \
  -install_name "@rpath/$(basename "$OUT")" -o "$OUT" \
  "$WORK/jna/native/dispatch.c" "$WORK/jna/native/callback.c" "$FFI_LIB"

echo
echo "완료: Runtime/Frameworks/$(basename "$OUT") ($(du -h "$OUT" | cut -f1))"
echo "  JNI 함수 $(nm -gU "$OUT" | grep -c ' _Java_')개"
