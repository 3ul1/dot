#!/usr/bin/env bash

case "$1" in
  move)
    if yabai -m query --windows --window | grep -q '"is-floating": *true'; then
      case "$2" in
        west)  yabai -m window --move rel:-30:0 ;;
        east)  yabai -m window --move rel:30:0  ;;
        north) yabai -m window --move rel:0:-30 ;;
        south) yabai -m window --move rel:0:30  ;;
      esac
      exit 0
    fi

    yabai -m window --swap "$2" 2>/dev/null && exit 0

    nephew="first_nephew"
    [[ "$2" == "south" || "$2" == "east" ]] && nephew="last_nephew"
    for target in sibling "$nephew"; do
      yabai -m window "$target" --insert "$2" 2>/dev/null && yabai -m window --warp "$target" && exit 0
    done
    ;;

  resize)
    d=50
    [[ "$2" == "shrink" ]] && d=-50

    info=$(yabai -m query --windows --window)
    yabai -m config focus_follows_mouse off

    if echo "$info" | grep -q '"split-type": *"vertical"'; then
      if echo "$info" | grep -q '"split-child": *"first_child"'; then
        yabai -m window --resize right:"$d":0
      else
        yabai -m window --resize left:"$((-d))":0
      fi
    elif echo "$info" | grep -q '"split-type": *"horizontal"'; then
      if echo "$info" | grep -q '"split-child": *"first_child"'; then
        yabai -m window --resize bottom:0:"$d"
      else
        yabai -m window --resize top:0:"$((-d))"
      fi
    fi

    yabai -m config focus_follows_mouse autofocus
    ;;
esac
