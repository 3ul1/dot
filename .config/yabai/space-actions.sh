#!/usr/bin/env bash

case "$2" in
  q) space=1 ;;
  w) space=2 ;;
  e) space=3 ;;
  r) space=4 ;;
  t) space=5 ;;
  y) space=6 ;;
  [1-6])
    yabai -m query --spaces --display 2 >/dev/null 2>&1 || exit 0
    space=$((7 + $2)) # Skip the secondary display's buffer Space.
    ;;
  *) exit 2 ;;
esac

if [ "$1" = "focus" ]; then
  space_info=$(yabai -m query --spaces --space "$space") || exit 1

  # Focus the monitor directly if the target Space is already visible
  if echo "$space_info" | grep -Eq '"is-visible":[[:space:]]*true'; then
    display=$(echo "$space_info" | grep -Eo '"display":[[:space:]]*[0-9]+' | tr -dc '0-9')
    yabai -m display --focus "$display"
  else
    skhd -k "ctrl + alt - $2"
  fi
else
  yabai -m window --space "$space"
fi
