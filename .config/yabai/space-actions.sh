#!/usr/bin/env bash

case "$2" in
  q) space=1; key="q" ;;
  w) space=2; key="w" ;;
  e) space=3; key="e" ;;
  r) space=4; key="r" ;;
  t) space=5; key="t" ;;
  y) space=6; key="y" ;;
  [1-6])
    if yabai -m query --spaces --display 2 >/dev/null 2>&1; then
      # 2 displays: map 1-6 to Spaces 8-13 (keys 2-6 and 0)
      space=$((7 + $2))
      [ "$2" -eq 6 ] && key="0" || key=$(($2 + 1))
    else
      # 1 display: map 1-6 directly to Spaces 7-12 (keys 1-6)
      space=$((6 + $2))
      key="$2"
    fi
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
    skhd -k "ctrl + alt - $key"
  fi
else
  yabai -m window --space "$space"
fi
