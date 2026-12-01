# In-App Android Self-Updater Setup (`v1.4.0+`)

**Aegis Hive** checks for newer releases directly against GitHub Releases (`pvkarthikk/galaxy-mutate`), verifies the downloaded APK's SHA-256 digest against the release's `.sha256` sidecar, and hands off to Android's system Package Installer via `FileProvider` — **no Play Store, Obtainium, or custom backend required**.

---

## 1. Persistent Release Signing (Required Once)

Android refuses in-place updates if the new APK's signing certificate differs from the currently installed APK.
Without a persistent keystore, CI fallback debug signing generates a fresh ephemeral certificate per runner (blocking in-place upgrades).

### Generate a Permanent Release Keystore

Run locally (never commit the `.jks` or `key.properties` file — both are ignored by `.gitignore`):

```bash
keytool -genkey -v \
  -keystore aegis-hive-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias aegis-hive
```

### Option A: GitHub Actions CI Secrets (Recommended)

Add these four **Repository Secrets** under **Settings -> Secrets and variables -> Actions**:

| Secret Name | Value |
| --- | --- |
| `KEYSTORE_BASE64` | Output of `base64 -w 0 aegis-hive-release.jks` |
| `KEYSTORE_PASSWORD` | Store password entered during `keytool` |
| `KEY_ALIAS` | `aegis-hive` (or your chosen alias) |
| `KEY_PASSWORD` | Key password entered during `keytool` |

When any tag (e.g., `1.4.0`) is pushed to GitHub:
1. `.github/workflows/ci.yml` decodes `KEYSTORE_BASE64` and passes `--build-name` and `--build-number="${GITHUB_RUN_NUMBER}"` to `flutter build apk --release`.
2. CI computes `<apk>.sha256` with `sha256sum`.
3. Both the signed APK and its `.sha256` file are attached to the GitHub Release.

### Option B: Local Signed Release Builds

Create `android/key.properties` (git-ignored):

```properties
storeFile=path/to/aegis-hive-release.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=aegis-hive
keyPassword=YOUR_KEY_PASSWORD
```

Then build with:

```bash
flutter build apk --release
```

---

## 2. Store / Clean-Room Toggle

To compile a build with the in-app self-updater disabled in Dart (for instance, paired with a separate store build flavor that strips `REQUEST_INSTALL_PACKAGES`):

```bash
flutter build apk --release --dart-define=ENABLE_SELF_UPDATE=false
```
