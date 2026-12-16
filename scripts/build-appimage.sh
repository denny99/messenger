#!/usr/bin/env bash
# Baut Omnigram für Linux und packt es als AppImage (braucht appimagetool).
#   scripts/build-appimage.sh             bauen und packen
#   scripts/build-appimage.sh --no-build  nur packen, vorhandenen Release-Build nehmen
#   scripts/build-appimage.sh --install   danach nach ~/Applications legen und im Startmenü
#                                         eintragen (auch matrix:-Links)
# Das AppImage nimmt GTK, WebKitGTK, libmpv, libsecret und Co. vom System; es ist für
# einen Rechner gedacht, auf dem auch gebaut werden kann (Pakete: docs/LINUX_TEST.md).
set -euo pipefail
cd "$(dirname "$0")/.."

build=1
install=0
for arg in "$@"; do
  case "$arg" in
    --no-build) build=0 ;;
    --install) install=1 ;;
    *) echo "unbekannt: $arg" >&2; exit 2 ;;
  esac
done

app_id=com.deltastone.chat-dev
case "$(uname -m)" in
  x86_64) flutter_arch=x64; appimage_arch=x86_64 ;;
  aarch64) flutter_arch=arm64; appimage_arch=aarch64 ;;
  *) echo "Architektur $(uname -m) nicht unterstützt" >&2; exit 1 ;;
esac
version=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
bundle=build/linux/$flutter_arch/release/bundle
appdir=build/linux/appimage/Omnigram.AppDir
out=build/linux/Omnigram-$version-$appimage_arch.AppImage

# appimagetool vom System oder aus build/tools (dort ohne Systempaket: das AUR-Paket
# appimagetool-bin zieht squashfuse, das sich mit anderen Paketen beißen kann).
# Liegt dort auch runtime-<arch>, nimmt appimagetool sie, statt sie zu laden.
tools=build/tools
appimagetool=$(command -v appimagetool || echo "$tools/appimagetool-$appimage_arch.AppImage")
[ -x "$appimagetool" ] || {
  echo "appimagetool fehlt: nach $tools/appimagetool-$appimage_arch.AppImage legen" >&2
  echo "  (https://github.com/AppImage/appimagetool/releases/tag/continuous)" >&2
  exit 1
}
runtime_args=()
[ -f "$tools/runtime-$appimage_arch" ] && runtime_args=(--runtime-file "$tools/runtime-$appimage_arch")

if [ "$build" = 1 ]; then
  export LANG=en_US.UTF-8
  flutter build linux --release
fi
[ -x "$bundle/messenger" ] || { echo "kein Release-Build unter $bundle" >&2; exit 1; }

rm -rf "$appdir"
mkdir -p "$appdir/usr/lib/omnigram" "$appdir/usr/share/applications"
cp -a "$bundle/." "$appdir/usr/lib/omnigram/"
install -m755 linux/packaging/AppRun "$appdir/AppRun"
install -m644 linux/packaging/$app_id.desktop "$appdir/$app_id.desktop"
install -m644 linux/packaging/$app_id.desktop "$appdir/usr/share/applications/$app_id.desktop"
for size in 128 256 512; do
  dir="$appdir/usr/share/icons/hicolor/${size}x${size}/apps"
  mkdir -p "$dir"
  rsvg-convert -w "$size" -h "$size" assets/logo/vector/logo_macos.svg -o "$dir/$app_id.png"
done
cp "$appdir/usr/share/icons/hicolor/512x512/apps/$app_id.png" "$appdir/$app_id.png"
ln -sf "$app_id.png" "$appdir/.DirIcon"

rm -f "$out"
ARCH=$appimage_arch VERSION=$version "$appimagetool" --no-appstream "${runtime_args[@]}" "$appdir" "$out"
echo "gebaut: $out"

[ "$install" = 1 ] || exit 0

# Ersetzen per mv: Ein laufendes Omnigram behält die alte Datei, bis es endet.
dest_dir=${OMNIGRAM_APPIMAGE_DIR:-$HOME/Applications}
dest=$dest_dir/Omnigram.AppImage
mkdir -p "$dest_dir"
install -m755 "$out" "$dest.new"
mv -f "$dest.new" "$dest"

data=${XDG_DATA_HOME:-$HOME/.local/share}
for size in 128 256 512; do
  install -Dm644 "$appdir/usr/share/icons/hicolor/${size}x${size}/apps/$app_id.png" \
    "$data/icons/hicolor/${size}x${size}/apps/$app_id.png"
done
mkdir -p "$data/applications"
sed -e "s|^Exec=.*|Exec=\"$dest\" %U|" -e "/^Exec=/a TryExec=$dest" \
  "linux/packaging/$app_id.desktop" >"$data/applications/$app_id.desktop"
update-desktop-database "$data/applications" 2>/dev/null || true
# Dolphin: Rechtsklick → Teilen → „Mit Omnigram teilen“ (wie das Teilen am Mac);
# statt Omnigram für alle Dateitypen unter „Öffnen mit“ einzutragen. KDE nimmt
# Service-Menüs außerhalb des Systems nur ausführbar an.
servicemenus="$data/kio/servicemenus"
mkdir -p "$servicemenus"
sed -e "s|^Exec=messenger|Exec=\"$dest\"|" linux/packaging/omnigram-share.desktop \
  >"$servicemenus/omnigram-share.desktop"
chmod +x "$servicemenus/omnigram-share.desktop"
xdg-mime default "$app_id.desktop" x-scheme-handler/matrix x-scheme-handler/$app_id 2>/dev/null || true
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
echo "installiert: $dest (Startmenü: Omnigram)"
