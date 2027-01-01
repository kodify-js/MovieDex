# MovieDex - Open Source Movie Streaming App

<p align="center">
  <img src="assets/images/screenshot-1.jpg" alt="MovieDex">
</p>

MovieDex is a Flutter-based movie and TV show streaming application that provides a beautiful user interface and rich features for streaming enthusiasts.

## Features

- 🎬 Movie & TV show streaming with multiple servers and automatic fallback
- 🌐 **Web (embed) player** – an in-app WebView player with a server switcher and pop-up/redirect blocking; works when native stream extraction fails
- ⬇️ **Offline downloads** – persistent queue, pause/resume (even after a restart), parallel segment downloads, AES-128 HLS, Wi-Fi only mode, built-in offline player
- 🔍 Advanced search, watchlist, watch history and continue watching
- 📱 Responsive layouts for phones, foldables, tablets and desktop (bottom bar / navigation rail, adaptive grids, two-pane settings)
- ✨ Smooth animations with a "Reduce motion" option
- ⚙️ Extensive settings: default player, seek duration, playback speed, subtitles style, download location/quality/connections, text size, start-up tab and more
- 🌙 Dark / AMOLED theme with custom accent colour and fonts
- 🔐 Optional account + cloud sync (Appwrite)
- 🌐 Proxy support

## Screenshots

<table>
  <tr>
    <td align="center">
        <img src="assets/images/screenshot-2.jpg" width="200px;" alt=""/>
    </td>
    <td align="center">
        <img src="assets/images/screenshot-3.jpeg" width="200px;" alt=""/>
    </td>
    <td align="center">
        <img src="assets/images/screenshot-4.jpeg" width="200px;" alt=""/>
    </td>
  </tr>
  <tr>
    <td align="center">
        <img src="assets/images/screenshot-5.jpeg" width="200px;" alt=""/>
    </td>
    <td align="center">
        <img src="assets/images/screenshot-6.jpeg" width="200px;" alt=""/>
    </td>
    <td align="center">
        <img src="assets/images/screenshot-8.jpeg" width="200px;" alt=""/>
    </td>
  </tr>
</table>

## Desktop Screenshots

<table>
  <tr>
    <td align="center">
        <img src="assets/images/desktop-screenshot-1.png" alt="Desktop Home"/>
    </td>
  <tr>
    <td align="center">
        <img src="assets/images/desktop-screenshot-2.png" alt="Desktop Player"/>
    </td>
  </tr>
</table>

## Setup Instructions

### Prerequisites
- Flutter SDK 3.27+ (stable channel)
- Android Studio / Xcode / VS Code
- A free [TMDB API key](https://www.themoviedb.org/settings/api)

### Build & run

```bash
git clone https://github.com/kodify-js/MovieDex.git
cd MovieDex
flutter pub get

# Configure keys (never commit env.json – it is git-ignored)
cp env.example.json env.json   # then put your TMDB key in it
flutter run --dart-define-from-file=env.json
```

Secrets are read at build time with `--dart-define`, so there is nothing to
edit in `lib/api/secrets.dart`. Only `TMDB_API_KEY` is required.

### Optional: accounts & cloud sync (Appwrite)

1. Create a project at [Appwrite Console](https://cloud.appwrite.io/) and add
   a Flutter platform with the package name `com.kodify.moviedex`.
2. Enable Email/Password auth, create a database with a watch-history and a
   user-list collection.
3. Fill `APPWRITE_PROJECT_ID`, `APPWRITE_DATABASE_ID`,
   `APPWRITE_WATCH_HISTORY_COLLECTION` and `APPWRITE_USER_LIST_COLLECTION` in
   `env.json` (and `APPWRITE_ENDPOINT` if you self-host).

Without these values the app works fully offline and simply hides sync.

### Development

```bash
flutter analyze          # static analysis (CI fails on errors)
flutter test             # unit tests (downloads, HLS parser, embed servers)
dart run build_runner build --delete-conflicting-outputs   # regenerate Hive adapters
```

CI (`.github/workflows/ci.yml`) runs analysis, tests and a debug APK build on
every pull request.

### Downloads – where are files stored?

* **Android:** `Download/MovieDex` by default. On Android 11+ this needs no
  storage permission. If the folder isn't writable, MovieDex asks for access
  or falls back to its app folder (`Android/data/com.kodify.moviedex/files`).
  You can change the location in *Settings › Downloads*.
* **iOS:** the app's Documents folder.
* **Desktop:** `~/Downloads/MovieDex`.

### Known limitations

* HLS downloads are saved as MPEG-TS data in an `.mp4` file. The in-app
  player (Android/ExoPlayer) and most desktop players handle this; some
  strict players (e.g. iOS Files preview) may not.
* DRM-protected streams (SAMPLE-AES / FairPlay / Widevine) cannot be downloaded.
* The web (embed) player needs Android, iOS or macOS; on Windows/Linux it
  opens the embed page in your browser.
* Embed servers are third-party sites whose availability changes; you can add
  your own URL template in *Settings › Playback*.

## Contributing

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feature/AmazingFeature`)
3. Commit your Changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the Branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details

## Acknowledgments

- [TMDB](https://www.themoviedb.org/) for providing the movie database
- [Flutter](https://flutter.dev/) for the amazing framework
- [Appwrite](https://appwrite.io/) for backend services

## Support

If you find this project helpful, please give it a ⭐️!

For help getting started with Flutter development, view the
[online documentation](https://flutter.dev/docs), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Contributors

### Core Team

- **[KodifyJs](https://github.com/kodify-js)** - *Project Lead*
  - Core architecture
  - Video player implementation
  - Content providers

### Contributors


<a href="https://github.com/Kodify-js/Moviedex/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Kodify-js/Moviedex" />
</a>


## Project Structure

Key features and their locations:

```
lib/
├── api/              # API and data layer
├── components/       # Reusable UI components
├── pages/           # Application screens
├── providers/       # State management
├── services/        # Business logic
└── utils/          # Helper functions (responsive breakpoints, orientation)
```

### Key Files

- `lib/api/contentproviders/` - Streaming source implementations
- `lib/components/content_player.dart` - Video player component
- `lib/services/watch_history_service.dart` - History tracking
- `lib/services/appwrite_service.dart` - Authentication
- `lib/services/cache_service.dart` - Local caching

See [CONTRIBUTING.md](CONTRIBUTING.md) for detailed project structure and contribution guidelines.

### DMCA disclaimer
The developers of this application do not have any affiliation with the content available in the app. It collects content from sources that are freely available through any web browser.
