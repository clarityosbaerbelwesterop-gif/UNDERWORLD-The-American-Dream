#!/usr/bin/env bash
# Run from the private, non-root host directory with DISPLAY :61 and PulseAudio ready.
set -eu
umask 077
export DISPLAY=:61 XAUTHORITY="$PWD/runtime/auth" XDG_RUNTIME_DIR="$PWD/runtime" XDG_DATA_HOME="$PWD/data"
export LD_LIBRARY_PATH="$PWD/../deps/usr/lib/x86_64-linux-gnu:${LD_LIBRARY_PATH:-}"
printf '[threading]\nworker_pool/max_threads=6\n[autoload]\nPrivatePad="*%s/pad.gd"\n' "$PWD" > override.cfg
echo $$ > runtime/game.pid
exec ./Underworld.x86_64 --display-driver x11 --rendering-method forward_plus --rendering-driver vulkan \
    --audio-driver PulseAudio --windowed --borderless --position 0,0 --resolution 1920x1080 --max-fps 60
