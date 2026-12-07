# Sideloading Manitee

Manitee is an unsigned IPA that AltStore, SideStore and Sideloadly can sign with a free Apple ID. The app uses no restricted entitlements: no push, iCloud, App Groups or Keychain Sharing. Its Stremio session key is stored in the app's own Keychain item.

The app targets **iOS 26.0**, so the device has to run iOS 26 or later.

## Build the IPA

### On a Mac

```bash
bash Scripts/build-unsigned-ipa.sh
```

The result is `build/Manitee.ipa`.

### With GitHub Actions

Push the project to GitHub, open **Actions → Build unsigned IPA → Run workflow**, then download `Manitee.ipa` from the run's **Artifacts** section. The workflow uses an unsigned `iphoneos` archive and the `macos-26` runner.

## Add the source to AltStore and SideStore

The source file is [`source.json`](source.json). Once the project is on GitHub as `PossiblyPengu/Manitee`, its address is:

```text
https://raw.githubusercontent.com/PossiblyPengu/Manitee/main/source.json
```

The address is fixed by that repository name. If the repository has another name or owner, change the two GitHub URLs in `source.json` and the address above.

The source lists `com.manitee.app` and points to the `Manitee.ipa` release asset. Until the first release exists, the entry has no downloadable IPA and `size` is 0. Publish it once:

1. On GitHub, open **Actions → Publish Manitee source → Run workflow**.
2. Enter version `1.0` and build `1`.
3. The workflow builds the unsigned IPA, creates the `v1.0` release, records its size in `source.json`, and commits the updated source.

Then add the source address:

- **AltStore Classic:** open the **Browse** tab, tap **Sources**, tap **+**, and paste the address.
- **SideStore:** open the **Sources** tab, tap **+**, and paste the address.

Manitee then appears in the source, and AltStore or SideStore signs it with your Apple ID. Future releases run the same workflow with a new version and build number.

## Install with AltStore

Use **AltStore Classic** with AltServer. AltStore PAL does not accept arbitrary IPAs.

1. Install AltServer on a Mac or PC and AltStore on the iPhone.
2. Connect the iPhone to the computer, or keep both on the same Wi-Fi network, and install AltStore's mail plug-in/profile as AltServer asks.
3. In AltStore, open **My Apps**, tap **+**, and select `Manitee.ipa`.
4. Sign in with your Apple ID. AltStore registers `com.manitee.app` and signs the app.
5. Refresh Manitee from **My Apps** before the seven-day free provisioning expires.

## Install with Sideloadly

1. Install Sideloadly on a Mac or PC and connect the iPhone.
2. Drag `Manitee.ipa` into Sideloadly.
3. Enter your Apple ID, then start. Sideloadly signs and installs the app.
4. Trust the developer in **Settings → General → VPN & Device Management** if iOS asks.
5. Reinstall or refresh before the seven-day free provisioning expires.

## Install with SideStore

SideStore also needs its pairing file and its local VPN setup before it can refresh apps on its own.

1. Install SideStore itself, then complete its pairing-file and VPN steps.
2. In SideStore, open **My Apps**, tap **+**, and select `Manitee.ipa`.
3. Sign in with your Apple ID and install.
4. Keep SideStore able to refresh before the seven-day expiry.

## Free Apple ID limits

- Apps signed with a free Apple ID expire after seven days and need a refresh.
- A free account can have three sideloaded apps at a time.
- The bundle identifier is `com.manitee.app`. If Apple says it is unavailable, change it before signing (Settings → the app's identity in Xcode, or `xcode_project` here) and rebuild the IPA.

## If Chromecast discovery asks for permission

Allow **Local Network** access when iOS asks. The app declares both `_googlecast._tcp` and `_CC1AD845._googlecast._tcp` in its Info.plist. Sideloading does not remove the Google Cast framework; AltStore, SideStore and Sideloadly re-sign it with the app.
