# urlluncher

A lightweight, fast, ad-free Flutter video player built to open and play videos directly from URLs or batch `.txt` playlist files—without the ads, pop-ups, redirects, or bloat of mobile browsers.

## Features
- **Direct URL & Smart Extraction**: Direct video links (`.mp4`, `.m3u8`, `.webm`, `.mkv`, `.mov`, `.ts`, `.mpd`) play immediately in the native player. Web page URLs are fetched and parsed (`<video>`, `<source>`, `og:video`, `twitter:player:stream`, and embedded stream URLs) to extract the real stream.
- **Hardened WebView Fallback**: If JS rendering blocks direct extraction, the app falls back to a hardened `flutter_inappwebview` that blocks ad/tracker domains, disables pop-ups/redirects (`onCreateWindow` returns `false`), and injects CSS/JS to auto-expand the video element.
- **Smooth Native Playback**: Powered by `media_kit` + `media_kit_video` with hardware decoding, buffering configuration, play/pause, seek bar, volume & brightness controls, fullscreen toggle, and error retry states.
- **Batch `.txt` Playlist Upload**: Load a `.txt` file containing one URL per line (blank lines and `#`/`//` comments are ignored). The first valid video loads and plays automatically, with **Previous / Next** buttons and a scrollable URL list below the player.
- **Minimalist Design**: Pure white (`#FFFFFF`) Light Mode with full Dark Mode support, 3-color palette (`#2563EB`, `#FFFFFF`/`#12141A`, `#111827`/`#F3F4F6`), modern rounded icons, responsive layout, and external input labels (no `hintText`).

## Setup & Running
1. Ensure you have Flutter (`>=3.24.0`, Dart `>=3.5.0`) installed.
2. Fetch dependencies:
   ```bash
   flutter pub get
   ```
3. Generate launcher icons:
   ```bash
   dart run flutter_launcher_icons
   ```
4. Analyze the code:
   ```bash
   flutter analyze
   ```
5. Run on a connected device or emulator:
   ```bash
   flutter run
   ```
6. Build a release APK (split per ABI to keep size small with `media_kit`):
   ```bash
   flutter build apk --release --split-per-abi
   ```

## Swapping the App Icon
Replace the placeholder files in `assets/icon/`:
- `assets/icon/app_icon.png` (1024×1024 square PNG)
- `assets/icon/app_icon_foreground.png` (1024×1024 transparent PNG for Android adaptive icons)

Then run:
```bash
dart run flutter_launcher_icons
```

## Sample `.txt` Playlist Format
```text
# Lines starting with # or // are ignored
https://example.com/video1.mp4
https://example.com/stream/playlist.m3u8
https://example.com/watch?v=sample
```

## Folder Structure
```text
lib/
  main.dart
  models/
    video_item.dart
  providers/
    playlist_provider.dart
  screens/
    home_screen.dart
  services/
    ad_block_rules.dart
    video_extractor_service.dart
  widgets/
    playlist_panel.dart
    url_input_bar.dart
    video_player_widget.dart
    webview_fallback_widget.dart
```
