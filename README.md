# 1618 for iPhone

[onkaryaglewad.in](https://www.onkaryaglewad.in) from my phone: it keeps the site up to date by itself and carries the site's admin.

| Tab | What it does |
|---|---|
| **Now** | Who's on the site, who's waiting for a reply, what the site says about me |
| **Talk** | Read and answer visitors' chats |
| **Posts** | Hide, show or delete songs and guestbook notes |
| **You** | Status, sleep, place, health, and a switch for everything this phone sends |
| **Site** | Sources, history, logins, light or dark, log out |

Also a "Right now" widget (Home Screen and Lock Screen) and Siri: "Good night 1618", "Set my status in 1618".

## What it sends by itself

- **Steps, distance, calories**: when iOS says Health changed, at most about hourly, and never while the phone is locked.
- **Town**: when I change town. The name and a position rounded to about 10 km, nothing closer.
- **Sleep and workouts**: off until switched on, because the site is public.

Anything missed is sent next time. Swiping the app closed can stop this until it's opened again. You > Activity lists what happened, without numbers or places.

## Logging in

The site key is used once to get this phone its own login, kept in the keychain. The key itself isn't stored. Disconnect the phone from the web admin, under Privacy. This needs the site's `/api/admin/phone`.

## Put it on the phone

Add `DEVELOPMENT_TEAM = <your team>` to `Support/Local.xcconfig` (Git ignores it), then run `./renew.sh`. A free Apple account signs for 7 days, so `./renew.sh --daily` has the Mac renew it in time; `--stop` turns that off.

## Where things are

- `Shared/`: used by the app and the widget (talking to the site, its data, wording, colours, Siri actions)
- `App/`: `Health.swift` and `Place.swift` send things, `Store.swift` holds the admin's data, `Views/` has the tabs
- `Widget/`: the widget
- `App/Shortcuts/`: "Good Night" and "Good Morning", which only call the app and hold no key

Debug builds read `SITE` from the environment, to test against a local copy of the site.

## Licence

[MIT](LICENSE). The Archivo font has [its own licence](Shared/Fonts/Archivo-LICENSE.txt).
