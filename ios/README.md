# Waylink for iPhone

SwiftUI, iOS 17 or later. A 1:1 port of the Android app: same screens, themes, fonts, motion and Bluetooth protocol.

- `Core/` is the shared logic (models, service and fuel maths, the cluster protocol, backups) as a Swift package, with tests.
- `Waylink/` is the app. New files in it are picked up by Xcode automatically.
- GitHub Actions builds it on a Mac, runs the core tests and takes simulator screenshots of each screen (`.github/workflows/ios.yml`).

## Install on your iPhone with a free Apple ID (7-day signing)

You need a Mac with Xcode 16 or later, your iPhone and a USB cable. No paid developer account.

1. **Get the code.** Clone the repo (or download it as a ZIP) and open `ios/Waylink.xcodeproj` in Xcode. The first open fetches the Google Mobile Ads package, which takes a minute.
2. **Add your Apple ID.** Xcode › Settings › Accounts › `+` › Apple ID.
3. **Pick your team.** Click the blue *Waylink* project, select the *Waylink* target › *Signing & Capabilities*. Tick *Automatically manage signing* and set *Team* to "Your Name (Personal Team)". Do the same for the *LiveTurns* target (the live turn on the lock screen), with the same team.
4. **Bundle id.** If Xcode says `app.waylink.ios` is taken, change it to something only you use, like `app.waylink.ios.krishna`. Then set the *LiveTurns* target's id to the same plus `.LiveTurns` (like `app.waylink.ios.krishna.LiveTurns`): iOS needs the lock screen part to sit under the app's id.
5. **Developer Mode.** Plug in the iPhone and trust the Mac. On the iPhone: Settings › Privacy & Security › Developer Mode › On (it restarts).
6. **Run.** Pick your iPhone at the top of Xcode and press ▶ (Cmd R).
7. **Trust yourself once.** The first launch is blocked: on the iPhone go to Settings › General › VPN & Device Management, tap your Apple ID and *Trust*. Open Waylink again.

### Every 7 days

Free signing expires after 7 days and the app stops opening (your data stays). Plug the phone in and press ▶ again. A free Apple ID can have 3 apps installed this way at once. If `git pull` stops on `project.pbxproj`, your team choice clashed with an update: run `git checkout ios/Waylink.xcodeproj`, pull again and pick the team once more.

## Notes

- **Purchases** use `Config/Waylink.storekit` when run from Xcode, so Friend, Backer and Patron can be bought for free to test. Real purchases need a paid account and the three product ids (`friend_120`, `backer_220`, `patron_520`) in App Store Connect. If the Support sheet shows no prices, set Product › Scheme › Edit Scheme › Run › Options › StoreKit Configuration to `Waylink.storekit`.
- **Ads** are Google's test ads (app id and native unit in `Config/Info.plist` and `Waylink/Ads/AdMob.swift`). Google's consent form shows first where the law asks for it. Swap in the real ids at publish.
- **What's different from Android**, because iOS doesn't allow it:
  - Turns can't be read from Google Maps or Apple Maps. Route has *Rehearse* and *Test one turn*; real turns from other apps don't reach the bike.
  - Calls reach the bike as "Phone call" (iOS doesn't share caller names). WhatsApp and SMS alerts and auto-reply aren't available.
  - Bike stickers are cut out with Apple's Vision instead of ML Kit; purchases use StoreKit 2 instead of Google Play.
