# SK8 Remaster iPod: porting status and engineering plan

## Goal

Add a real in-game music library for the player's iPod that can browse music from a user-selected Windows folder, show track title and artist, and provide play/pause/next/previous/playlist controls. The longer-term visual goal is to show a physical iPod in the skater's hand with a pull-out/put-away animation.

The current branch now has a clean-room local music overlay (see [SkatePod music overlay](IPOD.md)). This document distinguishes that implementation from the original custom-music work researched below and from the additional physical-device interaction; neither the game soundtrack replacement hook nor the physical device is integrated here.

After enabling **Optional SkatePod music overlay** in the Recomp Launcher, Ctrl+Shift+I opens the local overlay. It scans a user-selected folder, displays track filenames, and plays WAV through SDL on desktop builds. On Windows it also tries MP3/FLAC with Media Foundation. It does not import tracks into the game's soundtrack playlist or parse embedded artist/title metadata.

## Existing implementation researched

The public fork [dekp23/skate3recomp-customplayer](https://github.com/dekp23/skate3recomp-customplayer) already implements an advanced custom-music path:

- F7 opens an in-game custom music menu.
- User-selected tracks are copied into a `custom_music/tracks` directory.
- The fork imports playlist entries and mixes user audio with the game's 46 iPod soundtrack entries.
- It has previous/next, shuffle, playlist ordering, enable/disable, volume and now-playing pop-ups.
- Track title, artist and album tags are read; optional MusicBrainz/Cover Art Archive lookup is opt-in.
- The implementation converts user tracks through the runtime's FFmpeg decoder and injects replacement audio at the game's XMA/iPod stream decoding path.
- It includes a read-only Python MPF/MUS inspection tool and dedicated C++/Python tests.

The source fork describes the XMA slot/segment fingerprinting and playlist clock in `tools/skate3_music_import/README.md`. Its runtime integration depends on a custom ReXGlue SDK hook/decoder branch, not just the standalone player library.

The current SK8 Remaster SDK submodule exposes its normal XMA decoder and basic channel-conversion APIs, but the custom-player fork documents additional interfaces such as an XMA frame filter, stream decoder, and in-game file decoder. Those interfaces are not present in the current SDK's public audio headers inspected for this port. A compatible SDK-level implementation or clean backport is therefore part of the work; changing the submodule pointer alone is not a safe integration.

## Compatibility finding

The custom-player branch and this repository share history, but they have diverged:

- Custom-player branch: 27 commits ahead of the common ancestor.
- Current SK8 Remaster main: 45 commits ahead of that ancestor.
- GitHub reported the cross-fork draft PR as non-mergeable.
- The custom-player fork points its `third_party/rexglue-sdk` submodule to `dekp23/rexglue-skate3-customplayer` on `custom-music-hook`; this repository uses `mchughalex/rexglue-skate3` on `skate3-sdk-clean`.

For those reasons, the full custom-player branch must **not** be merged wholesale into the current renderer branch. That would risk reverting newer renderer and recompilation changes or introducing mismatched SDK APIs.

## Safe port sequence

1. **Bring across the read-only MPF/MUS inspector.** Keep the parser separate from runtime hooks; validate its Python tests and ensure it never writes into or modifies the user's game files.
2. **Port the playlist/library core.** Preserve author attribution and tests; keep OS folder selection and import logic isolated from the renderer.
3. **Rebase the required XMA frame filter and audio decode APIs onto the current ReXGlue SDK.** Do not replace the current SDK submodule pointer until its later changes have been reconciled.
4. **Integrate the runtime hook.** Verify the game's original iPod stream remains functional when custom music is disabled, and test prefetch, track transitions, song selection, pause/resume, and decoder lifetime.
5. **Add the in-game UI.** Start with a functional playlist / now-playing menu and track metadata display.
6. **Add the physical iPod separately.** The existing custom-player README documents a menu and pop-up, not a skater-held 3D device. A handheld model requires identifying the supported character attachment/animation hooks and building a compatible model, skeleton attachment, screen material and animation sequence.

## Functional acceptance tests

- User can select a music folder, import tracks, and see title/artist metadata.
- Supported file formats are explicit, with clear handling for corrupt or unsupported files.
- Playlist order, shuffle, previous/next, pause/resume and volume behave predictably.
- Original soundtrack works untouched when custom music is disabled.
- Audio does not pop, loop incorrectly, or break when the game prefetches or switches iPod slots.
- The music player can be closed without interrupting ordinary gameplay.
- Physical iPod appearance and hand animation are treated as a separate acceptance milestone.
- Tests pass on the current Windows build and the runtime continues to build on supported platforms.

## Attribution, license, and asset handling

The custom-player implementation originates from dekp23's public fork. During repository inspection, no top-level `LICENSE` file was found in that fork. The source may be publicly visible, but that alone does not grant permission to relicense or redistribute the new custom-player contributions.

Before copying those additions, obtain an explicit license or written permission from the author. Otherwise, implement a clean-room alternative from independently documented file-format behavior and tests, and avoid copying expressive code or implementation text. Do not replace the current ReXGlue SDK submodule with the custom fork as a shortcut.

Do not copy the game's copyrighted soundtrack, game dump, extracted assets, or other proprietary files into this repository.
