# SkatePod music overlay

First enable **Optional SkatePod music overlay** in the Recomp Launcher settings. Then press **Ctrl+Shift+I** in game to open the SkatePod overlay. On Windows, use **Browse** to choose a music folder; on other builds, enter its path. Press **Scan**, then choose a track. Closing the overlay leaves audio playing; use Stop to end playback. The keybind can be changed in the game's keybind settings.

- WAV playback is available on Windows, Linux, and macOS desktop builds.
- Windows builds also try MP3 and FLAC through Windows Media Foundation. Playback depends on Windows having a decoder for that file.
- The displayed track title comes from the filename. Embedded artist/title tags are not read yet.
- Space toggles play/pause while the SkatePod window is focused. Left and Right change tracks. The on-screen buttons provide the same controls.
- Music is loaded from the folder you select and is not copied into the game directory or repository.

The current implementation is a 2D overlay. It does not yet attach an iPod model to the skater or play a pull-out/put-away animation.
