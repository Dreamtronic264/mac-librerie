#!/bin/bash
# Librerie per la versione Mac del convertitore DreamCart 264 (Dreamtronic).
# Compila, per macOS 10.13 e successivi, in versione "universale" (Intel x86_64 + Apple Silicon arm64):
#   - wxWidgets 3.2.8 statico (interfaccia del programma)
#   - SDL 2 statico (serve a ffplay)
#   - ffmpeg, ffplay, ffprobe (GPL come la build per Windows: serve il filtro "eq"; nessuna libreria esterna, niente rete)
# e mette tutto in librerie-mac.tar.xz (cartelle wx/, bin/, licenze/), da estrarre in $HOME/deps.
set -euo pipefail
MIN=10.13
WX=3.2.8; SDL=2.30.11; FF=7.1.1
J=$(sysctl -n hw.ncpu)
P=$HOME/deps                      # stesso percorso usato poi per compilare il programma
S=$PWD/sorgenti; mkdir -p "$S" "$P/bin" "$P/licenze"
scarica() { [ -f "$S/$2" ] || curl -fsSL -o "$S/$2" "$1"; }
scarica https://github.com/wxWidgets/wxWidgets/releases/download/v$WX/wxWidgets-$WX.tar.bz2 wx.tar.bz2
scarica https://github.com/libsdl-org/SDL/releases/download/release-$SDL/SDL2-$SDL.tar.gz sdl.tar.gz
scarica https://ffmpeg.org/releases/ffmpeg-$FF.tar.xz ffmpeg.tar.xz
cd "$S"; tar xf wx.tar.bz2; tar xf sdl.tar.gz; tar xf ffmpeg.tar.xz

echo "=== wxWidgets $WX"
mkdir -p "$S/wxb"; cd "$S/wxb"
"$S/wxWidgets-$WX/configure" --prefix="$P/wx" --disable-shared --disable-debug --with-osx_cocoa \
    --enable-universal_binary=arm64,x86_64 --with-macosx-version-min=$MIN \
    --with-libpng=builtin --with-libjpeg=builtin --with-zlib=builtin --with-expat=builtin \
    --with-regex=builtin --without-libtiff --without-liblzma --disable-webview --disable-mediactrl > /dev/null
make -j"$J" > /dev/null
make install > /dev/null
cp "$S/wxWidgets-$WX/docs/licence.txt" "$P/licenze/wxWidgets_licence.txt"

echo "=== SDL $SDL"
cmake -S "$S/SDL2-$SDL" -B "$S/sdlb" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=$MIN -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST=OFF \
    -DCMAKE_INSTALL_PREFIX="$S/sdl" > /dev/null
cmake --build "$S/sdlb" -j "$J" > /dev/null
cmake --install "$S/sdlb" > /dev/null
cp "$S/SDL2-$SDL/LICENSE.txt" "$P/licenze/SDL2_LICENSE.txt"

for A in arm64 x86_64; do
    echo "=== ffmpeg $FF $A"
    mkdir -p "$S/ff-$A"; cd "$S/ff-$A"
    CROSS=""; [ "$A" != "$(uname -m)" ] && CROSS="--enable-cross-compile"
    PKG_CONFIG_PATH="$S/sdl/lib/pkgconfig" "$S/ffmpeg-$FF/configure" --prefix="$S/ffi-$A" \
        --arch=$A --target-os=darwin $CROSS --cc="clang -arch $A" --cxx="clang++ -arch $A" \
        --extra-cflags="-mmacosx-version-min=$MIN" --extra-ldflags="-mmacosx-version-min=$MIN" --extra-libs=-liconv \
        --pkg-config-flags=--static --enable-gpl --disable-shared --enable-static --disable-doc --disable-debug \
        --disable-network --disable-autodetect --enable-zlib --enable-bzlib --enable-iconv \
        --enable-sdl2 --enable-ffplay > /dev/null
    make -j"$J" > /dev/null
    make install > /dev/null
done
for b in ffmpeg ffplay ffprobe; do lipo -create "$S/ffi-arm64/bin/$b" "$S/ffi-x86_64/bin/$b" -output "$P/bin/$b"; done
cp "$S/ffmpeg-$FF/COPYING.GPLv2" "$P/licenze/ffmpeg_COPYING.GPLv2.txt"
printf 'ffmpeg %s (https://ffmpeg.org/releases/ffmpeg-%s.tar.xz), compilato con costruisci.sh di questo repository\n' $FF $FF > "$P/licenze/ffmpeg_SORGENTI.txt"

echo "=== controllo"
lipo -info "$P/bin/ffmpeg" "$P/bin/ffplay"
otool -L "$P/bin/ffplay" | head -20 || true
"$P/bin/ffmpeg" -hide_banner -version | head -1 || true
for b in ffmpeg ffplay; do vtool -show-build "$P/bin/$b" 2>/dev/null | grep -E 'minos|version' | head -2 || otool -l "$P/bin/$b" | grep -A3 -E 'LC_BUILD_VERSION|LC_VERSION_MIN' | head -8; done || true
