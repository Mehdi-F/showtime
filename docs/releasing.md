# Releasing

**Pushing to `main` puts the app online.** The site is updated and a new APK is
published, with nothing else to confirm. Work on a branch, wait for its checks to
pass, then merge.

## What runs, and when

| Workflow | When | What it does |
| --- | --- | --- |
| `ci.yml` (CI) | Every push outside `main`, and pull requests | Analysis, tests, site build, Android build. Warns if `pubspec.lock` is out of date |
| `screens.yml` (Screens) | By hand, or on the branches it lists | Pictures of the main screens with sample data, and the built site opened in Chrome |
| `deploy.yml` (Deploy to GitHub Pages) | Push to `main` | Tests, then builds the site and publishes it on the `gh-pages` branch |
| `release-apk.yml` (Android APK) | Push to `main`, or by hand | Tests, builds and signs the APK, checks its signature, publishes the release `build-N` |

A failing test stops both the site and the APK from being published.

For a change that only touches the documentation, add `[skip ci]` to the last
commit message: nothing is rebuilt.

To get an APK to try before merging, run **Android APK** by hand on the branch
(*Actions → Android APK → Run workflow*). It is also published as a release, so
it becomes the latest one on the releases page.

Flutter is fixed at 3.38.5 in the four workflows, and Java at 21 where Android is
built. When changing the version, change it everywhere. Flutter 3.50 and later
needs Gradle 9.3.

## Secrets

In *Settings → Secrets and variables → Actions* on GitHub:

| Secret | Used for |
| --- | --- |
| `TMDB_API_KEY` | TMDB, on the site and in the APK |
| `SHOWTIME_KEYSTORE_B64` | The signing key file, as base64 text |
| `SHOWTIME_KEYSTORE_PASSWORD` | Its password |

`ci/read_signing_key.sh` reads the last two. It forgives spaces and line breaks
added when pasting from a phone, and says which of the two is wrong without ever
printing them.

## The signing key

Android only installs an update signed with the same key as the version already
on the phone. So:

- **Keep the key file and its password somewhere safe, outside GitHub.** GitHub
  never shows a secret again. If the key is lost, everyone has to uninstall the
  app and install it again.
- Builds made on a computer use its debug key, and do not install over a release.

`release-apk.yml` refuses to publish an APK that is not signed with the Showtime
key, whose SHA-256 fingerprint is written in the workflow.

### Declaring it in Firebase

Google sign-in on Android only works for signatures Firebase knows. The Showtime
key's SHA-1 fingerprint is:

```
7C:02:EE:DC:87:1C:F9:99:C3:CB:9B:42:59:FD:C7:86:76:FE:91:05
```

It goes in *Firebase console → Project settings → Your apps → Android app
(`com.example.showtime`) → Add fingerprint*. To use the Google window in builds
made on a computer, add that computer's debug fingerprint too:

```
keytool -list -v -alias androiddebugkey -storepass android -keystore ~/.android/debug.keystore
```

## If something goes wrong

| What you see | Where to look |
| --- | --- |
| The browser opens to sign in on Android | The phone's Google window failed. The usual reason is a signature missing from Firebase, see above |
| "missing initial state" when signing in on a Samsung phone | Samsung Internet lost the session halfway. It comes from that same browser sign-in |
| No posters, no search results | The build has no TMDB key |
| "App not installed" when updating | The APK is signed with another key |
| "Signing key" fails in the workflow | Its message names the secret to paste again |
| The site still shows the old version | Close its tabs and open it again: the browser had kept the old files |

## Tests

```
flutter test
```

- `test/logic/`, `test/models/`, `test/services/`, `test/utils/`: rules and data.
- `test/screens/`: the real app with sample data. Rewatching, the opening screen,
  the recap, large text.
- `test/ambiance/`, `test/sound/`, `test/recap/`: festive looks, sounds, and the
  recap's falling tickets.

`test_screens/harness.dart` provides the app with sample data and services that
stay in memory. Start from it for a new screen test.

### Looking at the screens without a phone

`test_screens/` draws the main screens into `test_screens/goldens/`, which git
does not keep:

```
flutter test --update-goldens test_screens/
```

The **Screens** workflow does the same and writes the pictures in its log as
base64 text. Its second job opens the built site in Chrome
(`tool/web_check/check.mjs`), including on a slowed-down computer and with
reduced motion, and photographs the opening screen.
