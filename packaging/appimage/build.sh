#!/bin/bash
# Baut OpenDock-x86_64.AppImage. Gedacht für Ubuntu 22.04 (alte glibc → läuft auf
# vielen Distributionen). Läuft als root in einem Container, z. B.:
#   docker run --rm -v "$PWD:/src" -w /src ubuntu:22.04 packaging/appimage/build.sh
# Ergebnis: dist/OpenDock-x86_64.AppImage
set -euxo pipefail

QT_VERSION=6.8.3
KF_VERSION=v6.10.0
LINUXDEPLOY=1-alpha-20251107-1
LINUXDEPLOY_QT=1-alpha-20250213-1

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK=${WORK:-/tmp/opendock-appimage}
DIST=$ROOT/dist
DEPS=$WORK/deps
APPDIR=$WORK/AppDir
mkdir -p "$WORK" "$DIST" "$DEPS"
rm -rf "$APPDIR"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
  build-essential git curl ca-certificates file pkg-config autoconf automake libtool libtool-bin \
  cmake ninja-build python3-pip python3-venv breeze-icon-theme \
  libssl-dev libcurl4-openssl-dev libzip-dev zlib1g-dev libreadline-dev \
  libgl1-mesa-dev libegl1-mesa-dev libvulkan-dev libxkbcommon-dev libxkbcommon-x11-0 \
  libfontconfig1 libfreetype6 libdbus-1-3 libglib2.0-0 libwayland-dev libwayland-cursor0 libwayland-egl1 \
  libx11-xcb1 libxcb-cursor0 libxcb-icccm4 libxcb-image0 libxcb-keysyms1 libxcb-randr0 \
  libxcb-render-util0 libxcb-shape0 libxcb-xinerama0 libxcb-xkb1

# --- Qt ---
python3 -m venv "$WORK/venv"
"$WORK/venv/bin/pip" install -q aqtinstall==3.3.0
"$WORK/venv/bin/aqt" install-qt linux desktop "$QT_VERSION" linux_gcc_64 -m qtshadertools qtwaylandcompositor -O "$WORK/qt"
QT=$WORK/qt/$QT_VERSION/gcc_64
export PATH=$QT/bin:$PATH CMAKE_PREFIX_PATH=$QT

# --- Kirigami (KDE Frameworks), direkt in den Qt-Baum ---
for p in extra-cmake-modules kirigami; do
  git clone -q --depth 1 --branch "$KF_VERSION" "https://invent.kde.org/frameworks/$p.git" "$WORK/$p"
  cmake -S "$WORK/$p" -B "$WORK/$p/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$QT" \
    -DCMAKE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QMLDIR=qml -DBUILD_TESTING=OFF -DBUILD_EXAMPLES=OFF
  cmake --build "$WORK/$p/build"
  cmake --install "$WORK/$p/build"
done

# --- Gerätewerkzeuge (Versionen wie im Flatpak) ---
export PKG_CONFIG_PATH=$DEPS/lib/pkgconfig LD_LIBRARY_PATH=$DEPS/lib:$QT/lib
for spec in libplist:2.7.0 libimobiledevice-glue:1.3.1 libusbmuxd:2.1.1 libtatsu:1.1.1 libimobiledevice:1.4.0 ideviceinstaller:1.2.0; do
  name=${spec%:*}; tag=${spec#*:}
  git clone -q --depth 1 --branch "$tag" "https://github.com/libimobiledevice/$name.git" "$WORK/$name"
  (cd "$WORK/$name" && ./autogen.sh --prefix="$DEPS" --without-cython && make -j"$(nproc)" && make install)
done

# --- Kern und Oberfläche ---
if ! command -v cargo >/dev/null; then
  curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
  . "$HOME/.cargo/env"
fi
cd "$ROOT"
OPENDOCK_SKIP_UI=1 cargo build --release --locked --target-dir "$WORK/target"
cmake -S linux -B "$WORK/qt-build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$WORK/qt-build"
DESTDIR="$APPDIR" cmake --install "$WORK/qt-build"
install -Dm755 "$WORK/target/release/opendock" "$APPDIR/usr/bin/opendock"

# Werkzeuge liegen neben dem Kern, dort sucht er zuerst.
TOOLS="idevice_id ideviceinfo idevicebackup2 idevicepair ideviceinstaller"
for t in $TOOLS; do install -m755 "$DEPS/bin/$t" "$APPDIR/usr/bin/$t"; done

# Lizenzen
LIC=$APPDIR/usr/share/licenses/opendock
mkdir -p "$LIC"
cp LICENSE THIRD_PARTY_LICENSES.md "$LIC/"
for p in libplist libimobiledevice-glue libusbmuxd libtatsu libimobiledevice ideviceinstaller kirigami; do
  mkdir -p "$LIC/$p"
  find "$WORK/$p" -maxdepth 1 \( -iname 'COPYING*' -o -iname 'LICENSE*' \) -exec cp -r {} "$LIC/$p/" \;
done

# Breeze-Symbole, damit Symbole auch unter GNOME & Co. erscheinen
mkdir -p "$APPDIR/usr/share/icons"
cp -a /usr/share/icons/breeze "$APPDIR/usr/share/icons/"

# --- AppImage ---
cd "$WORK"
base=https://github.com/linuxdeploy
curl -fsSLo linuxdeploy "$base/linuxdeploy/releases/download/$LINUXDEPLOY/linuxdeploy-x86_64.AppImage"
curl -fsSLo linuxdeploy-plugin-qt "$base/linuxdeploy-plugin-qt/releases/download/$LINUXDEPLOY_QT/linuxdeploy-plugin-qt-x86_64.AppImage"
chmod +x linuxdeploy linuxdeploy-plugin-qt
export APPIMAGE_EXTRACT_AND_RUN=1 PATH=$WORK:$PATH
export QMAKE=$QT/bin/qmake QML_SOURCES_PATHS=$ROOT/linux/qml
export EXTRA_QT_MODULES="waylandcompositor;svg"
export EXTRA_PLATFORM_PLUGINS="libqwayland-generic.so;libqwayland-egl.so;libqoffscreen.so"
export LDAI_OUTPUT=$DIST/OpenDock-x86_64.AppImage
args=()
for t in opendock $TOOLS; do args+=(--executable "$APPDIR/usr/bin/$t"); done
./linuxdeploy --appdir "$APPDIR" "${args[@]}" \
  --desktop-file "$APPDIR/usr/share/applications/org.opendock.OpenDock.desktop" \
  --icon-file "$ROOT/linux/org.opendock.OpenDock.png" \
  --plugin qt --output appimage
ls -lh "$DIST"
