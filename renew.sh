#!/bin/zsh
# Builds 1618 again and puts it on the iPhone, over Wi-Fi or a cable.
#
# A free Apple account signs an app for 7 days. This gets a fresh 7-day pass,
# so running it every few days keeps the app opening. The app's data stays.
#
#   ./renew.sh           renew, whatever's left
#   ./renew.sh --if-due  only when less than 4 days are left
#   ./renew.sh --daily   have the Mac do that every day at 13:00 (or when it next wakes)
#   ./renew.sh --stop    stop doing it every day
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

job=in.onkaryaglewad.app1618.renew
agent=~/Library/LaunchAgents/$job.plist
log=~/Library/Logs/1618-renew.log
if [[ ${1:-} == --stop ]]; then
  launchctl bootout gui/$UID/$job 2>/dev/null || true
  rm -f "$agent"; say "Daily renewal is off"; exit 0
fi
if [[ ${1:-} == --daily ]]; then
  launchctl bootout gui/$UID/$job 2>/dev/null || true
  rm -f "$agent"
  plutil -create xml1 "$agent"
  plutil -insert Label -string $job "$agent"
  plutil -insert ProgramArguments -json "[\"$PWD/renew.sh\",\"--if-due\"]" "$agent"
  plutil -insert StartCalendarInterval -json '{"Hour":13,"Minute":0}' "$agent"
  plutil -insert Nice -integer 10 "$agent"
  plutil -insert StandardOutPath -string "$log" "$agent"
  plutil -insert StandardErrorPath -string "$log" "$agent"
  launchctl bootstrap gui/$UID "$agent"
  say "Daily renewal is on. It writes to $log"; exit 0
fi

# Can't renew: only bother me once it's close to running out.
failed() {
  say "$1"
  if [[ $(left) -lt 2 ]]; then
    osascript -e 'display notification "Unlock your iPhone on the same Wi-Fi as this Mac, or plug it in." with title "1618 on your iPhone stops opening soon"' || true
  fi
  exit 1
}

if [[ ${1:-} == --if-due && $(left) -ge 4 ]]; then say "Nothing to do: $(left) days left"; exit 0; fi

phone=$(xcrun devicectl list devices 2>/dev/null | awk '/physical/ && /available|connected/' | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1) || true
[[ -n $phone ]] || failed "The iPhone isn't reachable. Will try again next time."

# Xcode keeps using a pass until it runs out, so set the old ones aside (the app's and its widget's).
aside=$(mktemp -d)
for p in "$passes"/*.mobileprovision(N); do
  [[ $(security cms -D -i "$p" 2>/dev/null | plutil -extract Entitlements.application-identifier raw - 2>/dev/null) == *.$id(|.widget) ]] && mv "$p" "$aside/"
done
mkdir -p .build
if ! xcodebuild -project App1618.xcodeproj -scheme App1618 -configuration Release -destination generic/platform=iOS \
     -derivedDataPath .build -allowProvisioningUpdates build > .build/build.log 2>&1; then
  for p in "$aside"/*(N); do mv "$p" "$passes/"; done
  failed "Couldn't build it: $(grep -E 'error:' .build/build.log | sort -u | head -5)"
fi
# Whichever runs out first counts.
until=$(for p in $app/embedded.mobileprovision $app/PlugIns/*/embedded.mobileprovision; do security cms -D -i $p 2>/dev/null | plutil -extract ExpirationDate raw -; done | sort | head -1)
xcrun devicectl device install app --timeout 90 --device $phone $app > .build/install.log 2>&1 || failed "Built, but it didn't reach the iPhone: $(tail -3 .build/install.log)"
print $until > .build/installed-until
say "Renewed. Works until $until"
