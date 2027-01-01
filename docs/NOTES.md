# How Roadie's areas work, and why

Read the section before changing the area. Setup and file layout: `DEVELOPMENT.md`.

## Car Bluetooth (head unit)
- The owner's head unit runs the MTC platform: its own Bluetooth app drives the Bluetooth
  chip, not Android's Bluetooth stack. Android's phone-remote (AVRCP) commands, media keys
  and key presses don't reach the phone; media keys land on Roadie's own media session.
- Song info comes from its broadcasts: `com.microntek.bt.report` (`music_info` =
  "title\nartist\nalbum", connect state, phone address) and `com.microntek.btmusic.report`
  (type/value pairs; any time, length or state fields are kept, see `Phone.kt`).
- The firmware's system is signed with the maker's own key, not Android's public test key,
  so the platform-signed APK gets no system powers there (Lab > Powers shows 0). What's left:
  ADB grants (notification access, secure settings) or a priv-app install (planner:
  System powers).
- Buttons try the head unit's Bluetooth service first (`MtcControl` in `CarBt.kt`: binds
  its services, calls zero-argument methods named like play/pause/next/previous). Unproven
  on the head unit as of 0.6.1.
- The phone's sound only starts after the head unit's Bluetooth app has opened, so Roadie
  opens it for ~1.5 s and comes back (`wakePlayer`). Only while Roadie is in front.
- Code: `lib/core/phone.dart` (PhoneLink), `Phone.kt`, `CarBt.kt`, `HeadUnitScan.kt`,
  `lib/screens/bt_lab_screen.dart`.

## Updates (sideloaded APK)
- `lib/core/updater.dart` downloads from GitHub Releases into the app cache
  (`updates/Roadie-<n>.apk`, `.part` while downloading, resumed with Range), tidied at every
  start and check. `Updater.kt` checks package, newer versionCode, same signer and GitHub's
  SHA-256 digest before Android's installer opens. Play installs never self-update.
- A signing key change makes updates impossible (Back up, uninstall, install, Restore).
