# Dodori

Dodori is a local music player for macOS 14 and later. It supports Apple silicon and Intel Macs. You can organize playlists, repeat tracks or an A–B selection, and adjust a live 12-band equalizer without an account or network connection.

[한국어 안내](../README.md) · [Equalizer](equalizer-en.png) · [Settings](settings-en.png)

![Library, player and waveform selection](player-en.png)

## Build

Open `Dodori.xcodeproj` in Xcode and run the Dodori scheme, or use the following commands in Terminal. The project was tested with Xcode 16.2.

```bash
git clone https://github.com/sendminder/dodori.git
cd dodori
./Scripts/build.sh
open "dist/도돌이.app"
```

The build creates a locally signed Universal app and `dist/Dodori-macOS.zip`. It does not include Apple notarization.

## Listen

- Drag files or folders from Finder or press ⌘O. Double-click a track to play. Press Space to pause or resume, and ⌘← or ⌘→ for the previous or next track.
- Create a playlist with ⌘N. Drag songs onto it, then reorder them with the search box empty. Delete removes songs from the current list. Removing a track from All Music also removes it from playlists and Favorites after confirmation. Your original files stay in place.
- Press ⌘R to cycle through repeat off, repeat all and repeat one. Right-click the repeat button to choose directly.
- Set the loop start with A and its end with B, or Shift-drag across the waveform. Drag either boundary to refine the selection. Esc clears the loop and restores the previous repeat mode.
- Open Settings with ⌘, to choose a language, change startup and import behavior, or adjust the arrow-key skip interval. System default follows your preferred languages and falls back to English. The player supports Korean, English, Japanese, Simplified and Traditional Chinese, German, Spanish, French and Brazilian Portuguese. Standard macOS controls follow the OS language.

## Equalizer

![Twelve faders and a preamp](equalizer-en.png)

Press ⌥⌘E or click **EQ** in the player. Adjust each band from −12 to +12 dB in half-decibel steps. Shift-drag across bands to sketch a curve. Double-click a fader to reset it. Use the switch to compare with the unprocessed sound. Lower the preamp if the sound distorts after boosting multiple bands.

Choose one of seven presets or click **+** to save your own. Settings and presets persist locally. Music files remain where you put them.

## Tests and licensing

Run `./Scripts/test.sh` to test the library, localization, transport, loop boundaries and the rendered frequency response. Add `--device` to exercise audio hardware with the test player muted. A local FFmpeg installation enables optional tests with five file formats.

[MIT License](../LICENSE) · [Third-party notices](../THIRD_PARTY_NOTICES.md) · [Artwork credits](artwork.md)
