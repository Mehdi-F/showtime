# Architecture

Showtime is one Flutter app with two targets, web and Android. It has no server
of its own: it talks to Firebase (sign-in and Firestore) and to the TMDB API.

## Where things are

| Folder | Contents |
| --- | --- |
| `lib/main.dart` | Start-up, the providers, and the switch between the sign-in screen and the app |
| `lib/screens/` | One file per screen. `home_shell.dart` holds the four tabs |
| `lib/widgets/` | Pieces shared by several screens, and the opening screen |
| `lib/providers/` | State the screens listen to: account, library, lists, settings, connection |
| `lib/services/` | Everything that talks to the outside: Firestore, TMDB, Google, notifications, files |
| `lib/logic/` | Rules with no interface: next episode, rewatches, recap figures, last title watched |
| `lib/models/` | Library item, rewatch, custom list, TMDB data |
| `lib/ambiance/` | The festive looks |
| `lib/recap/` | The yearly recap film |
| `lib/sound/` | Sound effects and the recap's soundtrack |
| `lib/l10n/` | All the wording, in French and English |
| `lib/theme/`, `lib/config/` | Colours and theme, constants and TMDB addresses |
| `lib/utils/` | Small helpers: dates, limited parallel loading, the hand-over from the site's page |
| `web/` | The page that loads the app, with its own opening screen |
| `android/` | The Android project, with the home screen widget in Kotlin |
| `test/`, `test_screens/` | Tests, and the pictures of the screens ([releasing.md](releasing.md)) |
| `tool/` | Scripts that make the logo and the sounds, and check the built site |

Where a feature only works on one platform, Dart picks the right file when
compiling (`body_store_io.dart` or `body_store_web.dart`), or the code checks
`kIsWeb`.

## What is stored in Firestore

```
users/{uid}                     displayName, email (lower case), photoUrl, friendUids
users/{uid}/library/{type_id}   one document per title: tv_1399, movie_603
users/{uid}/lists/{id}          name, items [{tmdbId, type}], createdAt
```

A library document only holds what the user did. Titles, posters and episode
lists always come from TMDB. Dates are stored as ISO 8601 text.

| Field | For | Meaning |
| --- | --- | --- |
| `tmdbId`, `type` | both | Which title. `type` is `tv` or `movie` |
| `status` | both | `watching`, `completed` or `plan_to_watch`. The app only ever writes `watching`: whether a title is finished is worked out from its episodes |
| `addedAt` | both | When it was added to the library |
| `favorite`, `favoritedAt` | both | Favourite, and since when |
| `watchedEpisodes` | series | Ticked episodes, as `s1e3: true` |
| `episodeWatchedAt` | series | When each one was watched, or rewatched last |
| `episodeRewatchCounts` | series | How many times each one was rewatched |
| `rewatch` | series | The rewatch in progress: start date and season, episodes left, episodes done |
| `completedRewatches` | series | Full rewatches finished |
| `lastActivityAt` | series | Last change. Also moves when an episode is unticked, so it does not mean "last watched" |
| `skipGapPrompt` | series | "Never ask again" for the earlier episodes question |
| `notificationsEnabled` | series | The bell |
| `watched`, `watchedAt` | movies | Seen, and when |
| `movieRewatchCount` | movies | How many times it was seen again |

Two things to know before changing this:

- A rewatch never touches `watchedEpisodes`. Stopping one leaves the normal
  progress exactly as it was.
- `lib/logic/last_watched.dart` decides which title was watched last. Use it
  rather than `addedAt` or `lastActivityAt`.

### Who can read what

Access is decided by `firestore.rules`, and only there: the keys in
`lib/firebase_options.dart` identify the project and protect nothing by
themselves. The rules file is **not in this repository**. It holds the email
addresses allowed in, so git ignores it. Keep a copy of it somewhere safe. To
put a change online:

```
firebase deploy --only firestore:rules
```

Whatever is changed in the rules, they have to keep these four promises:

- only the listed addresses get in, for every collection
- only the owner writes in their own documents
- a library or a list is read by its owner, and by whoever added the owner as a
  friend
- profile documents can be searched by email, but only by the listed addresses

## TMDB data and speed

`TmdbService` keeps the details, seasons, cast, photos, recommendations and
streaming services of each title on the device:

- on Android, one file per answer in the app's cache folder
- on the web, in IndexedDB

What is stored is shown at once, however old it is. If it is past its age limit
(12 hours for a series, 24 hours for a season, 7 days for the rest), it is
fetched again in the background and the screens update without a loading state.
Search and the trending lists are never stored.

Pulling down to refresh goes back to TMDB for the next minute. *Settings → Clear
cache* deletes what is stored.

Firestore keeps its own copy of the library on the device, so the library shows
up without a connection, and ticks made offline are sent later. A slim bar at
the top says when the app is offline.

## How the app starts

1. `main()` shows the opening screen straight away and prepares Firebase behind
   it.
2. The logo is traced in about one second. On the site, the page starts the
   tracing while the app downloads, and the app carries on from the same point.
3. The opening screen opens once the first screen has something to show, and
   after about two seconds in any case, unless Firebase itself is not ready yet.
   A tap skips it.
4. `AuthGate` shows either the sign-in screen or the app. Signing in starts the
   subscriptions to the library and the lists. Signing out stops them.
5. Notifications are set up after the opening screen, and the reminders are
   scheduled again a few seconds later.

The app opens on the Profile tab. The other tabs are built the first time they
are opened.

## Signing in

- **Web:** Firebase opens a Google window (`signInWithPopup`).
- **Android:** the phone's own Google account window
  (`lib/services/native_google_sign_in.dart`). If it cannot work on that phone,
  the app falls back to the browser.

The Android window only accepts apps whose signature is declared in Firebase. If
it stops working after a signing change, see [releasing.md](releasing.md).

## Settings

They stay on the device, under these keys: `settings_theme_mode`,
`settings_language`, `settings_ambiance`, `settings_sounds`,
`settings_enable_notifications`. The site's page also reads the ambiance, to
colour the logo before the app has loaded.

## Adding a piece of text

Add the key to both the `fr` and `en` parts of `lib/l10n/app_strings.dart`, then
use `context.tr('your.key')`.
