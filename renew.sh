#!/bin/zsh
# Builds 1618 again and puts it on the iPhone, over Wi-Fi or a cable.
#
# A free Apple account signs an app for 7 days. This gets a fresh 7-day pass,
# so running it every few days keeps the app opening. The app's data stays.
#
#   ./renew.sh           renew, whatever's left
#   ./renew.sh --if-due  only when less than 4 days are left
set -eu
cd "${0:A:h}"
id=in.onkaryaglewad.app1618
app=.build/Build/Products/Release-iphoneos/App1618.app
passes=~/Library/Developer/Xcode/UserData/"Provisioning Profiles"
say() { print "$(date '+%F %T')  $*" }
left() { # days left on the last copy that reached the phone
  local until=$(cat .build/installed-until 2>/dev/null) || { print 0; return }
  print $(( ( $(date -juf '%Y-%m-%dT%H:%M:%SZ' "$until" +%s) - $(date +%s) ) / 86400 ))
}

if [[ ${1:-} == --if-due && $(left) -ge 4 ]]; then say "Nothing to do: $(left) days left"; exit 0; fi

phone=$(xcrun devicectl list devices 2>/dev/null | awk '/physical/ && /available|connected/' | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1) || true
[[ -n $phone ]] || { say "The iPhone isn't reachable. Will try again next time."; exit 1 }

# Xcode keeps using a pass until it runs out, so set this app's old one aside.
aside=$(mktemp -d)
for p in "$passes"/*.mobileprovision(N); do
  [[ $(security cms -D -i "$p" 2>/dev/null | plutil -extract Entitlements.application-identifier raw - 2>/dev/null) == *.$id ]] && mv "$p" "$aside/"
done
mkdir -p .build
if ! xcodebuild -project App1618.xcodeproj -scheme App1618 -configuration Release -destination generic/platform=iOS \
     -derivedDataPath .build -allowProvisioningUpdates build > .build/build.log 2>&1; then
  for p in "$aside"/*(N); do mv "$p" "$passes/"; done
  say "Couldn't build it:"; grep -E 'error:' .build/build.log | sort -u | head -5; exit 1
fi
until=$(security cms -D -i $app/embedded.mobileprovision 2>/dev/null | plutil -extract ExpirationDate raw -)
xcrun devicectl device install app --timeout 90 --device $phone $app > .build/install.log 2>&1 || { say "Built, but it didn't reach the iPhone:"; tail -3 .build/install.log; exit 1 }
print $until > .build/installed-until
say "Renewed. Works until $until"
