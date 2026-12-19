#!/bin/bash
# Downloads the Spotify speaker program (go-librespot) once. Runs as root; safe to repeat.
BIN=/opt/go-librespot/go-librespot
[ -x "$BIN" ] && exit 0
mkdir -p /opt/go-librespot
curl -sfL -m 300 -o /tmp/go-librespot.tgz \
  https://github.com/devgianlu/go-librespot/releases/latest/download/go-librespot_linux_arm64.tar.gz \
  && tar -xzf /tmp/go-librespot.tgz -C /opt/go-librespot go-librespot && chmod +x "$BIN"
rm -f /tmp/go-librespot.tgz
[ -x "$BIN" ]
