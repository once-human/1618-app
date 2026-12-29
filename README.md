# 1618 for iPhone

Will replace the iPhone shortcuts behind [onkaryaglewad.in](https://www.onkaryaglewad.in) and carry its admin.

**Step 1 (now): a bare test app.** It finds out what iOS allows. Nothing leaves the phone.

| Question | Where it's tested |
|---|---|
| Does iOS wake the app when Health changes? | `App/Health.swift` |
| Does it notice a new town while closed? | `App/Place.swift` |
| Can the Mac renew the 7-day pass by itself? | `renew.sh` |

`App/Log.swift` keeps what happened and when, never health numbers or places.

## Put it on the phone

Add `DEVELOPMENT_TEAM = <your team>` to `Support/Local.xcconfig` (Git ignores it), then run `./renew.sh`. `./renew.sh --daily` has the Mac renew it before the 7 days run out; `--stop` turns that off.

## Next

2. Website: a login for the phone that can be cancelled
3. Automatic updates, status, widget, Siri shortcuts
4. Admin screens
5. Switch over from the old shortcuts
