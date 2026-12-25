#!/bin/bash
#
# shaderc 를 **SPIRV-Tools 의 C API 까지 내보내는** iOS(arm64) 공유 라이브러리로 빌드한다.
#
# ── 왜 필요한가 ──────────────────────────────────────────────────────────────
# 마인크래프트 26.4 부터 셰이더를 만들 때마다 SPIR-V 를 검증한다
# (PipelineValidator.validateSPIRV → LWJGL `SPV.spvValidateBinary`). LWJGL 의 SPV 바인딩은
# 따로 라이브러리를 열지 않고 shaderc 라이브러리에서 spv* 55개를 **전부** 찾는다.
# 기존 libshaderc.dylib 에는 그중 15개가 없어서 게임 초기화가 끝난다:
#
#     NullPointerException: A required function is missing: spvSoftwareVersionString
#
# GameLauncher 가 26.4 이상에만 `-Dorg.lwjgl.shaderc.libname=…` 으로 이 파일을 연다.
# 26.3 이하는 검증된 기존 libshaderc.dylib 을 그대로 쓴다.
#
# 산출물: Runtime/Frameworks/libshaderc_spv.dylib
set -euo pipefail

REF="${1:-v2026.3}"   # LWJGL 3.4.3 이 쓰는 버전 (doc/notes/3.4.3.md)
MIN_IOS="17.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/Runtime/Frameworks/libshaderc_spv.dylib"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

command -v cmake >/dev/null || { echo "cmake 가 필요합니다: brew install cmake"; exit 1; }

echo "▸ shaderc ($REF) 와 의존성 받는 중…"
git clone -q --depth 1 --branch "$REF" https://github.com/google/shaderc.git "$WORK/src" 2>/dev/null
( cd "$WORK/src" && python3 utils/git-sync-deps ) >"$WORK/sync.log" 2>&1 || { tail -20 "$WORK/sync.log"; exit 1; }

echo "▸ 빌드 (arm64, iOS $MIN_IOS+)"
cmake -S "$WORK/src" -B "$WORK/build" \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MIN_IOS" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_MACOSX_BUNDLE=OFF \
  -DBUILD_SHARED_LIBS=OFF \
  -DCMAKE_CXX_FLAGS="-DSHADERC_SHAREDLIB -DSHADERC_IMPLEMENTATION" \
  -DSHADERC_SKIP_TESTS=ON -DSHADERC_SKIP_EXAMPLES=ON \
  -DSHADERC_SKIP_EXECUTABLES=ON -DSHADERC_SKIP_COPYRIGHT_CHECK=ON \
  -DSPIRV_SKIP_EXECUTABLES=ON -DSPIRV_SKIP_TESTS=ON \
  -DENABLE_GLSLANG_BINARIES=OFF >"$WORK/cmake.log" 2>&1 || { tail -20 "$WORK/cmake.log"; exit 1; }
cmake --build "$WORK/build" --target shaderc_combined -j"$(sysctl -n hw.ncpu)" >"$WORK/make.log" 2>&1 \
  || { grep -m5 error "$WORK/make.log"; exit 1; }

# 정적 라이브러리 하나로 합쳐진 것을 통째로 넣고, C API 만 내보낸다.
# ⚠️ 위의 SHADERC_SHAREDLIB 가 없으면 shaderc_* 가 숨김 심볼로 컴파일돼 하나도 안 나간다.
printf '_shaderc_*\n_spv[A-Z]*\n' > "$WORK/exports"
mkdir -p "$(dirname "$OUT")"
xcrun --sdk iphoneos clang++ -target "arm64-apple-ios$MIN_IOS" -dynamiclib -O2 -Wl,-dead_strip \
  -Wl,-force_load,"$WORK/build/libshaderc/libshaderc_combined.a" \
  -Wl,-exported_symbols_list,"$WORK/exports" \
  -install_name "@rpath/$(basename "$OUT")" -o "$OUT"
strip -x "$OUT"

count() { nm -gU "$OUT" | grep -c " _$1" || true; }
if [ "$(count shaderc_)" -lt 45 ] || [ "$(count spv)" -lt 55 ]; then
  echo "내보낸 함수가 모자랍니다: shaderc_* $(count shaderc_)개 · spv* $(count spv)개"; rm -f "$OUT"; exit 1
fi

echo
echo "완료: Runtime/Frameworks/$(basename "$OUT") ($(du -h "$OUT" | cut -f1))"
echo "  shaderc_* $(count shaderc_)개 · spv* $(count spv)개"
