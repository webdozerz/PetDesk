# Privacy

PetDesk runs entirely on your Mac. It has no analytics and no network entitlement, so the App Sandbox does not let the app itself connect anywhere.

## Updates

The only network traffic is the update check, done by the Sparkle updater's own helper service bundled with the app. It downloads `appcast.xml` (the list of versions) from the GitHub releases of this repository and, if you agree to install, the new DMG. It sends nothing about you and no system profile: GitHub sees your IP address and a User-Agent with the PetDesk and Sparkle versions. Automatic checks (once a day) run only if you allow them when PetDesk asks on the second launch; you can still check by hand from the menu.

## What it sees and why

| Source | What PetDesk uses | What it never does |
|---|---|---|
| Keyboard and mouse (Input Monitoring) | The fact that a key or button was pressed, to animate the paws, count combos and grow the pet | Record which keys were pressed or what you typed |
| Secure input (password fields) | Whether macOS has secure input on, to make the pet cover its eyes | macOS does not deliver key presses to any app during secure input |
| Clipboard | The change counter, to play the "copied" animation | Read what was copied |
| Microphone and camera | Whether some app is using them, to keep the pet quiet on calls | Open the devices or capture audio or video |
| Audio output | Which processes are playing sound, to make the pet dance | Listen to the audio |
| Calendar (only if you turn reminders on) | Upcoming events and their join links, to show a reminder | Send events anywhere or change them |
| Files dropped on the pet | Security-scoped bookmarks, so the shelf survives a restart | Copy or upload the files |
| Terminal hook, agents, `petdesk://` links | The first word of a finished command, its status, an agent's state | Read command arguments or output |

## What is stored

Settings, pet growth and mood, daily counters and file shelf bookmarks, in the app's own sandbox container on this Mac. Deleting the app and its container removes everything.
