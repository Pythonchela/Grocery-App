# __NAME__ app

This repository holds **only what is specific to this customer**: `customer.json` (name, app id,
addresses, version, colours) and `mark.png` (the logo). The app's code is the shared Grozi core, taken at
the version named under `core` in `customer.json`. Do not copy core code into this repository.

## Change something about this customer

Edit `customer.json` or replace `mark.png`, commit to `main`. GitHub Actions builds the app and keeps the
`.aab` (for Play) and `.apk` under *Actions → the latest run → Artifacts*.

To raise the version shown in Play, increase the number after the `+` in `"version"` (it must go up every upload).

## Move this customer to a newer core version

Change `"core": { "ref": "v1.0.0" }` to the new tag, commit, check the build, then upload it to Play.
Core versions change only for features and bug fixes.

## One-time setup (GitHub → this repository → Settings → Secrets and variables → Actions)

| Secret | What it is |
| --- | --- |
| `CORE_REPO_TOKEN` | a read-only token that can read the core repository |
| `ANDROID_KEYSTORE_BASE64` | this customer's signing key file, encoded: `base64 -w0 their.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | the key file's password |
| `ANDROID_KEY_ALIAS` | the key's alias |
| `ANDROID_KEY_PASSWORD` | the key's password |
| `GOOGLE_SERVICES_JSON_BASE64` | *(optional)* their Firebase file, encoded the same way, for push notifications |

Make the key once per customer (never reuse another customer's):
`keytool -genkeypair -v -keystore their.jks -alias their -keyalg RSA -keysize 2048 -validity 10000`
and **keep a backup of it in two places outside GitHub**. If it is lost, the app can never be updated.

Keep this repository **private**.
