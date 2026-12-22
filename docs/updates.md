# YouFork Music updates

The release workflow compiles YouFork Music with the GitHub repository that runs it, using
`YOUFORK_MUSIC_REPO=owner/repository`. It checks that repository’s public GitHub Releases,
independently of upstream. Local builds default to `unknwn-co/YouFork-Music`. Set `YOUFORK_MUSIC_REPO` to an empty value to disable remote checks for a local build.

- The first check shows “Checking version…” once per cold launch, with the same updater layout as YouFork.
  After 15 minutes, returning to an idle app can check again in the background.
- The latest stable release with a compatible, verifiable APK is required when its version exceeds
  the installed version. A full-screen prompt offers download and install, with no skip action.
- If GitHub cannot be reached before any newer version has been confirmed, the app can open.
  Once confirmed, that minimum version is saved locally and remains required offline.
- The app picks the first matching Android ABI, downloads the APK from the configured repository,
  and verifies the SHA-256 digest provided by GitHub. A verified download can be reused on retry.
- The `youpipe/updater` channel verifies the APK package and build number before opening a
  PackageInstaller session. Android verifies the signing key and asks the user to confirm. If
  permission to install from this source is missing, Android Settings opens. Return to the app and retry.

## Release validation

1. Publish the source to a public GitHub repository. Configure the signing secrets documented in
   [release.md](release.md) with the same key for every build you want to update.
2. Push a stable tag such as `v1.0.1`. The workflow builds and attaches per-ABI APKs and embeds its
   own GitHub repository. Build numbers use an offset above the initial development build.
3. Install the first APK, then publish `v1.0.2` with the same signing key.
4. Reopen the first version. Confirm that the required update screen appears, the APK is downloaded
   in-app, Android confirms installation, and the new version opens with the original data.

Android treats `com.unknwnco.youforkmusic` as a separate app from the previous `com.unknwnco.musicverse` package. Install the first signed release of the new package separately. Subsequent releases must retain the new package ID and the same signing key. Previously distributed builds are not retroactively controlled by this updater.
