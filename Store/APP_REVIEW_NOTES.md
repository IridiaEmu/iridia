# App Review notes (paste into App Store Connect → App Review Information → Notes)

Iridia is an emulator for GameCube software (Guideline 4.7). It does not include, download or link
to any games, BIOS/firmware or encryption keys. Players add their own legally obtained game files
(their own disc backups or homebrew) through the Files app or the in-app Import button.

**How to test**
- The app opens to an empty library. To try it, add a homebrew GameCube program (.dol), e.g. from
  devkitPro's open-source examples, or your own disc backup (.iso/.rvz) via Import → Browse.
- Tap a game, then Play. Tap ☰ (bottom of the controller) for the pause menu.

**In-App Purchase: "Unlock Full Version" (non-consumable)**
- Iridia is free. Free play: each console (GameCube, Wii, Wii U) gets
  15 minutes of free play every 24 hours on the device, shared by all games on that console,
  so players can see how Iridia runs on their device. It refills every 24 hours without
  limit and never expires, so the free version always stays usable. It is a limited free version,
  not a time-based trial of the app.
- The amount is stated before play (on the unlock screen, in Settings, and in a notice when a game
  starts). While playing, the time left is shown next to the speed readout, with a warning 1 minute
  before it runs out. Time in the pause menu doesn't count.
- When the time runs out the game is saved and paused, and the unlock screen shows when free play is
  back on that console (for example "Free play on GameCube is back in 23h 59m"), with the price, what
  the purchase adds, Restore Purchases, and Quit Game. Other consoles are not affected.
- The purchase removes every limit on every console, including consoles added in later updates.
- To review the purchase without playing: tap **Unlock** at the top of the library, or Settings →
  Full Version. Restore Purchases is on the same screen.

**No JIT / no executable memory**
- The CPU is emulated with an interpreter only. The app requests no JIT or dynamic-code-signing
  entitlements and never maps executable memory.

**Network use** (no account, no analytics, no tracking)
- Free play reads the current time from www.apple.com (a HEAD request, nothing about the player is sent)
  so the 24 hours stay accurate if the device date is changed. It works offline.
- Optional cover art from GameTDB (the game's ID is sent to look up the image).
- Optional remote game sources the player adds themselves (WebDAV servers, often plain HTTP on a home
  network; this is why the app allows non-HTTPS loads).
- Optional Wi-Fi upload from the player's computer, and handing a game to the player's other devices
  (local network, Bonjour).

**Entitlements**
- Increased Memory Limit: some games use ~1.4 GB at higher internal resolutions.
- Extended Virtual Addressing: the emulated console's memory map is reserved as data (not executable).

**Open source**
- Iridia is free software under the GNU GPL v2 (or later), based on Dolphin, DolphiniOS and iCube.
  Source: [SOURCE REPOSITORY URL]. Licences and credits: Settings → About → Acknowledgements.

Contact: [YOUR NAME], [YOUR EMAIL], [YOUR PHONE]
