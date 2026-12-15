# PetDesk

[Русский](README.md) · **English**

A tiny pet that lives on your Mac desktop. It taps along as you type, covers its eyes while you enter a password, dozes off when you step away and purrs when you pet it with the mouse.

<p align="center"><img src="docs/demo.gif" width="312" alt="The cat types along with you, covers its eyes while you enter a password and cheers up when you pet it"></p>

Nine pets to choose from, all drawn in code:

<table>
  <tr>
    <td align="center"><img src="docs/pets/ugolek.png" width="140" alt="Ugolek the cat"><br><b>Ugolek</b><br>cat</td>
    <td align="center"><img src="docs/pets/ponchik.png" width="140" alt="Ponchik the bear"><br><b>Ponchik</b><br>bear</td>
    <td align="center"><img src="docs/pets/zefir.png" width="140" alt="Zefir the bunny"><br><b>Zefir</b><br>bunny</td>
    <td align="center"><img src="docs/pets/ryzhik.png" width="140" alt="Ryzhik the fox"><br><b>Ryzhik</b><br>fox</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/pets/mochi.png" width="140" alt="Mochi the shiba"><br><b>Mochi</b><br>shiba</td>
    <td align="center"><img src="docs/pets/kvaka.png" width="140" alt="Kvaka the frog"><br><b>Kvaka</b><br>frog</td>
    <td align="center"><img src="docs/pets/gosha.png" width="140" alt="Gosha the goose"><br><b>Gosha</b><br>goose</td>
    <td align="center"><img src="docs/pets/tosha.png" width="140" alt="Tosha the raccoon"><br><b>Tosha</b><br>raccoon</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/pets/oreshek.png" width="140" alt="Oreshek the hamster"><br><b>Oreshek</b><br>hamster</td>
    <td></td>
    <td></td>
    <td></td>
  </tr>
</table>

## What it does

- **Typing.** Paws hit the keyboard with your keystrokes. Fast typing builds a combo with sparks and confetti.
- **Passwords.** When macOS switches to secure input, the pet covers its eyes.
- **Sleep and petting.** It falls asleep when you are idle and is happy when you stroke it with the cursor.
- **Calls.** While the microphone or camera is in use, the pet goes quiet. It never opens the devices, it only asks macOS whether they are busy.
- **Screen sharing.** The pet window is hidden from screen sharing and screenshots (can be turned off).
- **Calendar.** Optional: five minutes before a meeting the pet walks out with a sign and a link to join.
- **Terminal and CI.** A shell hook (zsh, bash, fish) makes the pet cheer when a long command passes and droop when it fails. Scripts and CI can do the same with `open -g "petdesk://task?status=ok&name=deploy"`.
- **AI agents.** A bubble shows whether a coding agent is working, waiting for you or done.
- **Shortcuts.** Actions for Shortcuts.app and Spotlight: make the pet say something, call it, or play a reaction.
- **File shelf.** Drop files on the pet and it holds them until you drag them out.
- **Growth and mood.** The pet grows up as you work and gets tired when you skip breaks.
- **Seasons.** Holiday outfits, a daily gift and a birthday once a year.

Full description of every reaction and setting (in Russian): [PetDesk/README.md](PetDesk/README.md).

## Privacy

- PetDesk counts **that** a key was pressed, never **which** key. The app stores only counters, settings and bookmarks to files you dropped on the shelf.
- Nothing leaves your Mac: the app itself has no network entitlement. The only thing that goes online is the update check: it downloads the list of versions from the GitHub releases page and sends nothing about you; GitHub sees only your IP address and the PetDesk version.
- It runs in the macOS App Sandbox and does not use the Accessibility API.
- The clipboard reaction looks only at the change counter, not at the content.
- Calendar events are read on this Mac only and only if you turn the reminder on.

Details: [PRIVACY.md](PRIVACY.md).

## Install

Requirements: macOS 14 Sonoma or later, Apple silicon.

The easiest way is one command in Terminal. It downloads the latest release, puts PetDesk in Applications and opens it without the macOS warning: files downloaded with `curl` are not marked as coming from the internet.

```bash
curl -fsSL https://raw.githubusercontent.com/webdozerz/PetDesk/main/install.sh | bash
```

Without Terminal:

1. Download the latest `PetDesk-x.y.z.dmg` from [Releases](../../releases), open it and drag PetDesk to Applications.
2. Open PetDesk. Releases are not signed with an Apple Developer ID yet, so macOS refuses to open it the first time and says it cannot verify the developer. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down to the message about PetDesk and click **Open Anyway**, then confirm.

Or do steps 2–3 in one command:

```bash
xattr -dr com.apple.quarantine /Applications/PetDesk.app
```

You only need this for a DMG you downloaded yourself: updates delivered through the app open without a warning. If you would rather not trust a downloaded binary, [build it from source](#build-from-source): a build made on your own Mac opens without warnings.

### Updates

Starting with 1.1.0 PetDesk updates itself. On the second launch it asks whether to check for updates automatically; if you agree, it looks for a new version once a day and offers to install it. To check by hand: menu bar icon → **Check for Updates…**. Every update is signed with the author's key, and the app refuses a file with any other signature.

### Input Monitoring

On first launch macOS asks for **Input Monitoring** (System Settings → Privacy & Security → Input Monitoring). Without it the pet still lives on your desktop but does not react to typing.

Since 1.1.2 every release is signed with the same certificate, and the permission survives updates. Versions 1.0–1.1.1 were signed without one, so after updating from them to 1.1.2 macOS forgets the permission once, even though the PetDesk switch stays on. The pet tells you what to do: **remove PetDesk from the Input Monitoring list with "−"**, then choose "Allow Keyboard Reactions…" in the pet's menu.

## Build from source

Needs Xcode (for the Shortcuts metadata tool) and Swift 5.10+.

```bash
cd PetDesk
./build.sh
open build/PetDesk.app
```

`build.sh` signs with the first "Apple Development" identity in your keychain, or ad-hoc if there is none. With ad-hoc signing macOS asks for Input Monitoring again after every rebuild.

Preview of all pets in all states, without launching the app:

```bash
swift build && .build/debug/PetDesk --preview preview.png
```

Transparent PNG of every pet in every state (the pictures above are the `idle` frames):

```bash
.build/debug/PetDesk --export-sprites ~/Desktop/pets
```

### Publishing a release

GitHub Actions (`.github/workflows/release.yml`) publishes a release when `main` gets a version that has no release yet. To release, in one commit:

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `PetDesk/Resources/Info.plist`. Sparkle compares `CFBundleVersion`, so the build number must grow with every release.
2. Add a `## X.Y.Z — date` section to `CHANGELOG.md`: it becomes the release notes on GitHub and in the update window.

CI builds the DMG, writes `appcast.xml` with the update signature, checks it against the key in `Info.plist` and publishes the release. The app reads the list of versions from `appcast.xml` of the latest release. A push without a new version only checks the build.

The update signing key is created once. Without it CI does not publish a release and the app does not turn on update checks:

```bash
cd PetDesk && swift package resolve
.build/artifacts/sparkle/Sparkle/bin/generate_keys
```

`generate_keys` stores the private key in your keychain and prints the public one: put it into `SUPublicEDKey` in `PetDesk/Resources/Info.plist`. Then export the private key into the repository secret `SPARKLE_ED_PRIVATE_KEY` and delete the file:

```bash
.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-key.txt
gh secret set SPARKLE_ED_PRIVATE_KEY < sparkle-key.txt && rm sparkle-key.txt
```

Never lose or replace the key: installed copies accept only updates signed with it. Keep a backup, for example in a password manager.

The certificate the app itself is signed with is also created once. macOS ties the Input Monitoring permission to the signature: with one certificate for every release it survives updates, and without it CI signs the release ad-hoc and every update resets the permission.

```bash
./PetDesk/tools/make-signing-cert.sh ~/petdesk-signing
base64 -i ~/petdesk-signing/signing.p12 | gh secret set SIGNING_CERT_P12
gh secret set SIGNING_CERT_PASSWORD < ~/petdesk-signing/signing.password
```

Never replace the certificate either: a release signed with another one resets the permission for everyone again. Keep `signing.p12` and its password, for example in a password manager, and delete the folder.

#### Building the DMG by hand

```bash
cd PetDesk && ./release.sh
```

The result is `PetDesk/dist/PetDesk-<version>.dmg` and its SHA-256. The DMG window with the instructions background is laid out by [dmgbuild](https://github.com/dmgbuild/dmgbuild): `release.sh` runs it when it is installed (`pip install dmgbuild`) or [uv](https://docs.astral.sh/uv/) is there. Without them the DMG has no background. Without a Developer ID certificate in the keychain the app is signed ad-hoc and not notarized. With one, `release.sh` signs the app and the DMG with it and sends the DMG to Apple for notarization; store the notarization credentials once first:

```bash
xcrun notarytool store-credentials petdesk-notary --apple-id <apple-id> --team-id <team-id>
```

## Support the author

PetDesk is free. If you enjoy your pet, you can thank the author with a donation via T-Bank: [t.tb.ru/pm_short/5lM1tD5oliB](https://t.tb.ru/pm_short/5lM1tD5oliB). The same button is in the app, at the bottom of the left column of the Settings window.

## License

[MIT](LICENSE).
