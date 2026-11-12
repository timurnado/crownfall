#!/usr/bin/env bash
# Run a scene under a virtual display with software rendering (CI / headless containers).
cd "$(dirname "$0")/.." && exec xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 "$@" 2>&1 | grep -vE "ALSA|audio_driver|dummy driver|initialize \(servers/audio|^$"
