#!/bin/sh
# Commits every change after checking it for keys and personal details. Usage: ./commit.sh "short message"
# Personal words, one pattern per line, live in .private-words, which git ignores.
cd "$(dirname "$0")" || exit 1
[ -n "$1" ] || { echo "Give a message"; exit 1; }
[ -s .private-words ] || { echo ".private-words is missing or empty"; exit 1; }
keys='eyJ[A-Za-z0-9_-]{20}|sk-[A-Za-z0-9_-]{16}|gh[pousr]_[A-Za-z0-9]{20}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY'
mail='[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]{2,}'
address='(192\.168|10\.[0-9]+|172\.(1[6-9]|2[0-9]|3[01]))\.[0-9]+\.[0-9]+'
git add -A
found=$({
  git grep --cached -nIE "$keys|$address"
  git grep --cached -nIiE -f .private-words
  git grep --cached -nIE "$mail" | grep -vE '@example\.com|git@github\.com|noreply'
  git diff --cached --name-only --diff-filter=d | grep -E '\.(p8|p12|pem|key|mobileprovision|safetensors|wav|f32)$'
  printf 'message: %s\n' "$1" | grep -iE -f .private-words
})
[ -z "$found" ] || { echo "Not committed, personal details found:"; echo "$found" | cut -c1-160; exit 1; }
git commit -qm "$1" && git log -1 --format='%h %an <%ae> %s'
