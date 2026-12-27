#!/bin/sh
# Copies the assistant's files between Personal/ and the iPhone from .env. Git ignores Personal/.
# Usage: ./persona.sh push   replaces the files on the phone with those in Personal/
#        ./persona.sh pull   saves the phone's files to Personal/
cd "$(dirname "$0")" || exit 1
[ -f .env ] || { echo "Copy .env.example to .env and fill it in"; exit 1; }
. ./.env
folder="Library/Application Support/Agent"
mkdir -p Personal
for name in soul identity memory; do
  case "$1" in
    push) [ -f "Personal/$name.md" ] || continue
      set -- "$1" --source "Personal/$name.md" --destination "$folder/$name.md"; way=to ;;
    pull) set -- "$1" --source "$folder/$name.md" --destination "Personal/$name.md"; way=from ;;
    *) sed -n 2,4p "$0"; exit 1 ;;
  esac
  action=$1
  shift
  if xcrun devicectl device copy "$way" --device "$MIA_DEVICE_ID" --domain-type appDataContainer \
    --domain-identifier "$MIA_BUNDLE_ID" "$@" > build/persona.log 2>&1; then
    echo "$name.md: done"
  else
    echo "$name.md: not copied"
  fi
  set -- "$action"
done
[ "$1" = push ] && xcrun devicectl device process launch --terminate-existing --device "$MIA_DEVICE_ID" \
  "$MIA_BUNDLE_ID" | tail -1
