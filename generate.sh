#!/bin/sh
# Makes Mia.xcodeproj from project.yml with the signing team and bundle id from .env.
cd "$(dirname "$0")" || exit 1
if [ -f .env ]; then
  set -a
  . ./.env
  set +a
fi
export MIA_TEAM_ID="${MIA_TEAM_ID:-}" MIA_BUNDLE_ID="${MIA_BUNDLE_ID:-com.example.mia}"
mkdir -p build
exec xcodegen -q
