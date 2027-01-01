// MovieDex configuration.
//
// Never commit real keys. Pass them at build/run time instead:
//
//   flutter run --dart-define-from-file=env.json
//
// where env.json (git-ignored, see env.example.json) contains e.g.
//   { "TMDB_API_KEY": "xxxx", "APPWRITE_PROJECT_ID": "..." }
//
// Only TMDB_API_KEY is required. The Appwrite values are optional and enable
// account login + cloud sync.

const appName = "Movie Dex";

/// TMDB v3 API key (https://www.themoviedb.org/settings/api).
const apiKey = String.fromEnvironment('TMDB_API_KEY');

/// Appwrite (optional cloud sync)
const projectId = String.fromEnvironment('APPWRITE_PROJECT_ID');
const databaseId = String.fromEnvironment('APPWRITE_DATABASE_ID');
const watchHistoryCollection =
    String.fromEnvironment('APPWRITE_WATCH_HISTORY_COLLECTION');
const userListCollection =
    String.fromEnvironment('APPWRITE_USER_LIST_COLLECTION');
const continueWatchingCollection = String.fromEnvironment(
    'APPWRITE_CONTINUE_WATCHING_COLLECTION',
    defaultValue: 'continue_watching');

/// True when a TMDB key was provided at build time.
const bool hasApiKey = apiKey != '';

/// True when Appwrite sync is configured.
const bool hasAppwrite = projectId != '' && databaseId != '';
