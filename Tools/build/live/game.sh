#!/usr/bin/env bash
# Run from the private, non-root host directory with X11 and PulseAudio ready.
set -eu
umask 077
export DISPLAY="${DISPLAY:-:61}" XAUTHORITY="$PWD/runtime/auth" XDG_RUNTIME_DIR="$PWD/runtime" XDG_DATA_HOME="$PWD/data"
export LD_LIBRARY_PATH="$PWD/../deps/usr/lib/x86_64-linux-gnu:${LD_LIBRARY_PATH:-}"
# Render at the project's 1920×1080 viewport size. Let Vulkan downsample in
# its final blit, before copying the image to the 720p X11 stream surface.
cat > override.cfg <<EOF
[threading]
worker_pool/max_threads=8
[display]
window/stretch/mode="viewport"
window/stretch/aspect="keep"
[autoload]
PrivatePad="*$PWD/pad.gd"
EOF
echo $$ > runtime/game.pid
exec ./Underworld.x86_64 --display-driver x11 --rendering-method forward_plus --rendering-driver vulkan \
    --audio-driver PulseAudio --windowed --borderless --position 0,0 --resolution 1280x720 --disable-vsync --max-fps 60
