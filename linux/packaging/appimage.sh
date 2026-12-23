#!/bin/bash
# Met « flutter build linux --release » dans un seul fichier AppImage.
#
# GTK et le reste du bureau viennent du système ; GStreamer (les sons), absent
# de certaines distributions, est livré avec l'appli. À lancer sur la plus
# ancienne distribution prise en charge (Ubuntu 22.04).
set -euo pipefail
cd "$(dirname "$0")/../.."

bundle=build/linux/x64/release/bundle
app=build/appimage/AppDir
out=build/dist/Poker_Local-x86_64.AppImage
system=/usr/lib/x86_64-linux-gnu
rm -rf build/appimage
mkdir -p "$app" build/dist
cp -r "$bundle"/. "$app/"
cp linux/packaging/AppRun linux/packaging/*.desktop linux/packaging/poker_local.png "$app/"
chmod +x "$app/AppRun"

# Lecture des WAV et des MP3 vers PulseAudio, PipeWire ou ALSA.
mkdir -p "$app/lib/gstreamer-1.0"
for plugin in alsa audioconvert audiofx audioparsers audioresample autodetect \
  coreelements id3demux mpg123 playback pulseaudio typefindfunctions volume \
  wavparse; do
  cp "$system/gstreamer-1.0/libgst$plugin.so" "$app/lib/gstreamer-1.0/"
done
cp "$system/gstreamer1.0/gstreamer-1.0/gst-plugin-scanner" "$app/lib/"

# Leurs bibliothèques, sauf celles que GTK apporte déjà et celles du système.
needed() { ldd "$@" 2> /dev/null | awk '$2 == "=>" && $3 ~ /^\// { print $3 }' | sort -u; }
needed "$system/libgtk-3.so.0" "$app/lib/libflutter_linux_gtk.so" |
  xargs -n1 basename | sort -u > build/appimage/du-systeme
printf '%s\n' libasound.so.2 libgcc_s.so.1 libstdc++.so.6 >> build/appimage/du-systeme
needed "$app"/lib/gstreamer-1.0/*.so "$app"/lib/lib*_plugin.so "$app/lib/gst-plugin-scanner" |
  while read -r lib; do
    name=$(basename "$lib")
    if [[ ! -e $app/lib/$name ]] && ! grep -qxF "$name" build/appimage/du-systeme; then
      cp -L "$lib" "$app/lib/$name"
    fi
  done
ls "$app/lib"

tool=build/appimage/appimagetool
curl -fsSL -o "$tool" https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage
echo "ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0  $tool" | sha256sum --check --quiet
chmod +x "$tool"
ARCH=x86_64 "$tool" --appimage-extract-and-run "$app" "$out"
ls -lh "$out"
