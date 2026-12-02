# Waylink 27

The iPhone app in Apple's current design language (iOS 26 and later, the Liquid Glass look): the system tab bar that
shrinks as you scroll, large titles, system lists and sheets, SF Symbols, Swift Charts and Dynamic Type.
It installs next to the classic Waylink as its own app.

- **Project:** `ios/Waylink27.xcodeproj`, target and scheme *Waylink27*.
- **Bundle id:** `app.waylink.ios27`, name on the Home Screen *Waylink 27*, its own icon (with dark and tinted versions).
- **Shared code:** the app compiles the classic app's folder (`ios/Waylink`: data, Bluetooth, sheets, assets) and
  `ios/Core`, and adds its own screens in `ios/Waylink27`. Nothing in the classic app changes. Only
  `Waylink/App/WaylinkApp.swift` is left out, because Waylink 27 has its own app entry.
- **Data:** each app keeps its own data on the phone. Move it across with Settings › Backup & restore.

## Install on your iPhone (free Apple ID, 7-day signing)

Needs Xcode 26 or later and iOS 26 or later on the phone.

1. Open `ios/Waylink27.xcodeproj` in Xcode (the first open fetches the Google Mobile Ads package).
2. Select the *Waylink27* target › *Signing & Capabilities*, tick *Automatically manage signing*, pick your Personal Team.
3. If `app.waylink.ios27` is taken, change it to something only you use, like `app.waylink.ios27.yourname`.
4. Pick your iPhone at the top and press ▶. Trust the developer once in Settings › General › VPN & Device Management.

A free Apple ID can have 3 apps installed this way at once, so the classic Waylink and Waylink 27 use two of them.
Free signing also limits how many new app IDs you can create in a week, so keep the same bundle id once it works.
Like the classic app, it stops opening after 7 days until you press ▶ again.

## What's different from the classic app

- Light, dark or automatic, in your accent colour. The Paper themes, custom fonts and icon styles are classic-only.
- Search is a page on Today with the system search field. Quick actions and SOS sit in Today's toolbar.
- A ride recording or a route running shows under the tab bar; tap it to go back to it.
- Sheets are system sheets that size to their content. Their contents are still the shared ones, in system colours;
  they're next in line for the native treatment.
