#!/usr/bin/env bash
sleep 2

display_count=$(yabai -m query --displays | jq 'length')
[ "$display_count" -lt 2 ] && exit 0

d1=$(yabai -m query --spaces --display 1 | jq 'length')
d2=$(yabai -m query --spaces --display 2 | jq 'length')

# Only restore if the 6 + 7 split was lost
if [ "$d1" -ne 6 ] || [ "$d2" -ne 7 ]; then
  defaults import com.apple.spaces "${HOME}/.config/yabai/spaces_backup.plist"
  killall Dock
fi
