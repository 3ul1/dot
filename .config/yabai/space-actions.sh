#!/usr/bin/env bash

case "$2" in
  1|2|3|4|5|6)
    space="$2"
    key="$2"
    ;;
  q|w|e|r|t|y)
    case "$2" in
      q) offset=0; docked_key="q"; undocked_key="u" ;;
      w) offset=1; docked_key="w"; undocked_key="q" ;;
      e) offset=2; docked_key="e"; undocked_key="w" ;;
      r) offset=3; docked_key="r"; undocked_key="e" ;;
      t) offset=4; docked_key="t"; undocked_key="r" ;;
      y) offset=5; docked_key="y"; undocked_key="t" ;;
    esac

    # Offset by +1 when docked to skip the empty buffer Space 7
    if yabai -m query --spaces --display 2 >/dev/null 2>&1; then
      key="$docked_key"
      space=$((8 + offset))
    else
      key="$undocked_key"
      space=$((7 + offset))
    fi
    ;;
esac

if [ "$1" = "focus" ]; then
  space_info=$(yabai -m query --spaces --space "$space")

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
