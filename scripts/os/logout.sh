#!/usr/bin/env bash
set -u

export PATH="/run/current-system/sw/bin:/run/wrappers/bin:/usr/bin:/bin:${PATH:-}"

if command -v hyprshutdown >/dev/null 2>&1; then
    exec hyprshutdown
fi

if response="$(hyprctl dispatch 'hl.dsp.exit()' 2>&1)" && [[ "$response" == "ok" ]]; then
    exit 0
fi

# Keep supporting Hyprland releases that still use the legacy dispatcher.
exec hyprctl dispatch exit
