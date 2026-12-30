#!/bin/bash
# Builds the App Store archive. Signed locally with no certificate, so entitlements are kept;
# the real distribution signature is added when the archive is exported.
# Usage: archive.sh TEAM_ID BUILD_NUMBER
set -uo pipefail
xcodebuild archive -project Gym.xcodeproj -scheme Gym -configuration Release -destination 'generic/platform=iOS' \
  -archivePath Gym.xcarchive DEVELOPMENT_TEAM="$1" CURRENT_PROJECT_VERSION="$2" \
  CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Automatic -quiet > build.log 2>&1
status=$?
grep -E "error:|warning:|FAILED" build.log | sort -u
exit $status
