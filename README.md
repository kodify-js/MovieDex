<h1 align="center">MovieDex</h1>

![MovieDex cover showing the current logo alongside Home, title details, and Discover on mobile](assets/images/moviedex-cover.webp)

<p align="center">
  Discover movies, TV shows, and anime. Save what interests you, pick up where you left off, and take downloads offline.
</p>

<p align="center">
  <a href="https://github.com/kodify-js/MovieDex/releases">Download</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

MovieDex is an open-source Flutter app for browsing and watching movies, shows, and anime. It adapts to phones, tablets, and desktops. Your watchlist and viewing progress are stored locally, with optional Appwrite sync.

## What you can do

- **Find something to watch.** Browse trending titles, use Explore to combine genres with year, rating, runtime, and language filters, or turn on Anime mode for anime-focused browsing and search.
- **Watch and resume.** Open trailers from title details, switch streaming servers, and pick up a movie or episode from Continue Watching. Use Library to open a local video or paste a media link. Share a title with its poster on Android, iOS, and macOS.
- **Watch offline.** Queue downloads, pause and resume them across restarts, and play completed downloads from Library. Choose a storage location and enable Wi-Fi-only downloads in Settings.
- **Set up playback your way.** Change subtitle styling, seek intervals, playback speed, and the default player. Customize the interface with an AMOLED theme, a custom accent, larger text, or reduced motion.

## Screenshots

### Mobile

| Home | Title details | Explore |
| :---: | :---: | :---: |
| <img src=".github/images/moviedex-mobile-home.webp" alt="Mobile Home with a featured film and the bottom navigation" width="240"> | <img src=".github/images/moviedex-mobile-details.webp" alt="Title details with a synopsis and playback and download controls" width="240"> | <img src=".github/images/moviedex-mobile-explore.webp" alt="Discover in Explore mode with an Adventure filter and a poster grid" width="240"> |

| Downloads | My List | Settings |
| :---: | :---: | :---: |
| <img src=".github/images/moviedex-mobile-downloads.webp" alt="Active, paused, and completed downloads in Library" width="240"> | <img src=".github/images/moviedex-mobile-watchlist.webp" alt="Saved titles under My List in Library" width="240"> | <img src=".github/images/moviedex-mobile-settings.webp" alt="Mobile playback settings with player, resume, and seek controls" width="240"> |

### Desktop

![MovieDex on desktop showing a featured film and the Top movies today collection](.github/images/moviedex-desktop.webp)

| Library | Video player |
| :---: | :---: |
| ![Desktop Library with recent videos and controls for opening files and links](.github/images/moviedex-desktop-library.webp) | ![Desktop video player with playback controls and the Up Next queue](.github/images/moviedex-desktop-player.webp) |

The screenshots show MovieDex with fictional titles and sample artwork.

## Build from source

Use Flutter 3.50 on the stable channel, the toolchain for your target platform, and a [TMDB API key](https://www.themoviedb.org/settings/api) for catalog access.

```bash
git clone https://github.com/kodify-js/MovieDex.git
cd MovieDex
flutter pub get
```

Create an `env.json` file in the repository root and replace the placeholder with your TMDB API key.

```json
{
  "TMDB_API_KEY": "YOUR_TMDB_API_KEY"
}
```

```bash
flutter run --dart-define-from-file=env.json
```

Git ignores `env.json`. Flutter reads these values at build time and embeds them in the client, so keep server credentials out of this file.

### Package for Linux

```bash
./scripts/package_linux.sh
```

The script writes `build/linux/MovieDex-<version>-linux-<arch>.tar.gz`. Extract the archive and run `./moviedex` directly, or run `./install.sh` from the extracted folder to add MovieDex to your app menu. Use `./install.sh --uninstall` to remove the app menu installation.

### Optional account sync

MovieDex runs without an account. To enable sign-in and sync across devices, create an [Appwrite project](https://cloud.appwrite.io/) and enable Email/Password authentication. Register your target platform using the application identifier for your build (`com.kodify.moviedex` on Android).

Create a server API key for the project with these scopes: `databases.read`, `databases.write`, `tables.read`, `tables.write`, `columns.read`, `columns.write`, `indexes.read`, and `indexes.write`.

```bash
python3 scripts/setup_appwrite.py \
  --endpoint 'https://<REGION>.cloud.appwrite.io/v1' \
  --project-id '<PROJECT_ID>'
```

The script prompts for the server API key or reads `APPWRITE_API_KEY` from the shell environment. It provisions the `moviedex` database and three tables for watch history, saved titles, and Continue Watching, with per-user row permissions. Merge the client configuration it prints into `env.json` and rebuild.

For an existing setup, rerun the script against the same project and database to provision any missing tables. Pass `--database-id` if you use a custom database ID. If setup returns 401 or 403, check that the key belongs to the project at the supplied endpoint and has all eight scopes. For a self-hosted server behind a reverse proxy, check that it forwards the `X-Appwrite-Project` and `X-Appwrite-Key` headers.

Continue Watching syncs native playback progress when you're signed in with sync enabled. The app uses the `continue_watching` table by default. Set `APPWRITE_CONTINUE_WATCHING_COLLECTION` if your table has a different ID.

## Playback and downloads

- The in-app embed player runs on Android, iOS, and macOS. On Windows and Linux, embed links open in the browser. Server availability depends on the provider.
- The default download folder is `Download/MovieDex` on Android, `Downloads` inside the app’s Documents folder on iOS, and `MovieDex` inside the system Downloads folder on desktop. Android may fall back to app storage if the public folder is unavailable.
- Some HLS downloads use MPEG-TS data in an `.mp4` file, which may require MovieDex’s built-in player. Downloads require a supported stream.
- Press `?` in the video player to see keyboard shortcuts. Use `Space` or `K` to play or pause, the arrow keys to seek or adjust volume, and `F` for fullscreen.

## Development

```bash
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

When you change Hive models, regenerate their adapters with `dart run build_runner build --delete-conflicting-outputs`. The [CI workflow](.github/workflows/ci.yml) runs analysis and tests, then builds a debug Android APK.

Read the [contribution guide](CONTRIBUTING.md) before opening a pull request. Report bugs and feature requests in [GitHub Issues](https://github.com/kodify-js/MovieDex/issues).

## License and credits

MovieDex is released under the [MIT License](LICENSE). It uses [Flutter](https://flutter.dev/), [TMDB](https://www.themoviedb.org/) for catalog metadata, and [Appwrite](https://appwrite.io/) for optional account sync. Streaming sources are operated by third parties.
