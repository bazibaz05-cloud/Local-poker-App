#!/bin/bash
# Outils de compilation et de test sur Ubuntu 22.04.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
  ca-certificates clang cmake curl file git libgl1-mesa-dri libgles2 \
  gstreamer1.0-alsa gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
  gstreamer1.0-pulseaudio libgstreamer-plugins-base1.0-dev \
  libgstreamer1.0-dev libgtk-3-dev ninja-build pkg-config pulseaudio \
  unzip xauth xvfb xz-utils zip > /dev/null
