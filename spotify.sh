#!/bin/bash
# Runs the Pi as a Spotify Connect speaker named "Kitchen" (go-librespot).
# Started by the kitchen-spotify service (set up by card-sync.sh) as the kitchen user.
# Anyone on the home Wi-Fi with Spotify Premium can pick "Kitchen" in the Spotify app.
# The dashboard reads what's playing, and sends play/pause/skip/volume, through
# go-librespot's local control port (3678, this Pi only).
BIN=/opt/go-librespot/go-librespot
CONF=$HOME/.config/go-librespot
NAME=$(cd "$(dirname "$0")" && python3 -c 'import settings; print(settings.load_config()[0].get("spotify_name") or "Kitchen")' 2>/dev/null)
NAME=${NAME:-Kitchen}
mkdir -p "$CONF"
export PULSE_SERVER="unix:$XDG_RUNTIME_DIR/pulse/native"   # the desktop sound system (PipeWire)

# Sound goes through the desktop's sound system, so wait until it is up.
for i in $(seq 1 60); do [ -S "$XDG_RUNTIME_DIR/pulse/native" ] && break; sleep 2; done

# Pick the speaker: a Bluetooth speaker if connected, else a USB one, else the screen's
# HDMI sound. Checked again every 20 seconds, so a speaker switched on later is used too.
pick_speaker() {
  command -v pactl >/dev/null || return
  SINKS=$(pactl list short sinks 2>/dev/null | awk '{print $2}')
  BEST=$(echo "$SINKS" | grep -i bluez | head -1)
  [ -z "$BEST" ] && BEST=$(echo "$SINKS" | grep -i usb | head -1)
  [ -n "$BEST" ] && [ "$(pactl get-default-sink 2>/dev/null)" != "$BEST" ] && pactl set-default-sink "$BEST"
}
pick_speaker
( while sleep 20; do pick_speaker; done ) &

# Use the Pi's own network-name service if it is running, else go-librespot's built-in one.
MDNS=builtin
systemctl is-active --quiet avahi-daemon && MDNS=avahi

cat > "$CONF/config.yml" <<YML
device_name: "$NAME"
device_type: speaker
audio_backend: pulseaudio
zeroconf_enabled: true
zeroconf_backend: $MDNS
credentials:
  type: zeroconf
  zeroconf:
    persist_credentials: true
server:
  enabled: true
  address: localhost
  port: 3678
YML
exec "$BIN" -config_dir "$CONF"
