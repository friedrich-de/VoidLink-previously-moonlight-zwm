#!/usr/bin/env bash
# Called only on a disposable, binary-excluded copy of the iOS checkout.
set -euo pipefail
export LC_ALL=C
export IPHONEOS_DEPLOYMENT_TARGET=14.0
root="$PWD"
scratch="$1"
mkdir -p "$scratch"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
cc="$(xcrun --sdk iphoneos --find clang)"
jobs="$(sysctl -n hw.logicalcpu)"
ios_cmake=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$sdk"
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DCMAKE_BUILD_TYPE=Release)
while read -r name url commit; do
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]]
  git init -q "$scratch/$name"
  git -C "$scratch/$name" fetch -q --no-tags --depth=1 "$url" "$commit"
  git -C "$scratch/$name" -c advice.detachedHead=false checkout -q --detach FETCH_HEAD
  test "$(git -C "$scratch/$name" rev-parse HEAD)" = "$commit"
done < BuildScripts/native-sources.tsv

# Match the AV1-capable FFmpeg used by this branch (it uses internal CBS APIs).
ff="$scratch/FFmpeg"
(
  cd "$ff"
  ./configure --target-os=darwin --arch=arm64 --cc="$cc" --sysroot="$sdk" \
    --extra-cflags="-arch arm64 -miphoneos-version-min=14.0" \
    --extra-ldflags="-arch arm64 -miphoneos-version-min=14.0" \
    --enable-cross-compile --disable-all --disable-autodetect --disable-x86asm \
    --enable-avcodec --enable-avformat --enable-avutil --enable-muxer=flv --enable-decoder=av1
  make -j "$jobs" libavcodec/libavcodec.a libavformat/libavformat.a libavutil/libavutil.a
)
for lib in libavcodec libavformat libavutil; do
  mkdir -p "libs/FFmpeg/lib/iOS" "libs/FFmpeg/include/$lib"
  cp "$ff/$lib/$lib.a" "libs/FFmpeg/lib/iOS/"
  # Keep the app's header inventory: FFmpeg's private opus.h otherwise
  # shadows the audio codec's public opus.h on recursive header search paths.
  for header in "libs/FFmpeg/include/$lib/"*.h; do
    cp "$ff/$lib/${header##*/}" "$header"
  done
done

# VoidLink only uses SDL for playback. Keep CoreAudio and its iOS session support.
cmake -S "$scratch/SDL2" -B "$scratch/sdl-build" "${ios_cmake[@]}" \
  -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST=OFF -DSDL_TESTS=OFF -DSDL_AUDIO=ON \
  -DSDL_VIDEO=OFF -DSDL_RENDER=OFF -DSDL_JOYSTICK=OFF -DSDL_HAPTIC=OFF -DSDL_HIDAPI=OFF
cmake --build "$scratch/sdl-build" --config Release --target SDL2-static --parallel "$jobs"
mkdir -p libs/SDL2/lib/iOS
sdl_archive="$(find "$scratch/sdl-build" -name libSDL2.a -type f)"
test -f "$sdl_archive"
cp "$sdl_archive" libs/SDL2/lib/iOS/libSDL2.a
cp "$scratch/SDL2/include/"*.h libs/SDL2/include/
if [[ -f "$scratch/sdl-build/include/SDL_config.h" ]]; then
  cp "$scratch/sdl-build/include/SDL_config.h" libs/SDL2/include/
fi

cmake -S "$scratch/Opus" -B "$scratch/opus-build" "${ios_cmake[@]}" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DBUILD_SHARED_LIBS=OFF \
  -DOPUS_BUILD_TESTING=OFF -DOPUS_BUILD_PROGRAMS=OFF
cmake --build "$scratch/opus-build" --config Release --target opus --parallel "$jobs"
mkdir -p libs/opus/lib/iOS
opus_archive="$(find "$scratch/opus-build" -name libopus.a -type f)"
test -f "$opus_archive"
cp "$opus_archive" libs/opus/lib/iOS/libopus.a
cp "$scratch/Opus/include/"*.h libs/opus/include/opus/

(
  cd "$scratch/OpenSSL"
  perl ./Configure ios64-xcrun no-shared no-module no-dso no-tests no-apps \
    "-isysroot$sdk" -miphoneos-version-min=14.0
  make -j "$jobs" build_libs
)
mkdir -p libs/OpenSSLSource/lib libs/OpenSSLSource/include
cp "$scratch/OpenSSL"/lib{ssl,crypto}.a libs/OpenSSLSource/lib/
cp -R "$scratch/OpenSSL/include/openssl" libs/OpenSSLSource/include/
python3 BuildScripts/configure-source-openssl.py
mkdir -p "$scratch/notices"
cp "$scratch/FFmpeg/COPYING.LGPLv2.1" "$scratch/notices/FFmpeg-LGPL-2.1.txt"
cp "$scratch/FFmpeg/COPYING.LGPLv3" "$scratch/notices/FFmpeg-LGPL-3.txt"
cp "$scratch/SDL2/LICENSE.txt" "$scratch/notices/SDL2.txt"
cp "$scratch/Opus/COPYING" "$scratch/notices/Opus.txt"
cp "$scratch/OpenSSL/LICENSE.txt" "$scratch/notices/OpenSSL.txt"
cp LICENSE.txt "$scratch/notices/VoidLink.txt"
cp BuildScripts/native-sources.tsv "$scratch/notices/native-sources.tsv"
for archive in libs/{FFmpeg,SDL2,opus}/lib/iOS/*.a libs/OpenSSLSource/lib/*.a; do
  test "$(lipo -archs "$archive")" = arm64
done
shasum -a 256 libs/{FFmpeg,SDL2,opus}/lib/iOS/*.a libs/OpenSSLSource/lib/*.a > "$scratch/source-built-inputs.sha256"
