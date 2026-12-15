# Customer apps

Each customer gets **their own app** (name, logo, Play listing, signing key) and **their own server and
database**, all from this one codebase (the "core").

**The rule:** customer-specific changes are made in that customer's own GitHub repository, never in the
core. The core changes only for functionality: a new feature or a bug fix, for everyone.

```
core repo (this one)                  customer repo  (one per customer, private)
  marketplace_app/ laravel-backend/     customer.json   name, app id, addresses, colours, version, core version
  tools/customer.mjs                    mark.png        their logo
  customer-template/                    .github/workflows/build.yml   builds the app on GitHub
```

## Start a new customer

1. Make the folder for their repo:
   ```powershell
   node tools/customer.mjs scaffold fresh-mart "Fresh Mart" com.freshmart.app --core <your-github>/<core-repo> --ref v1.0.0 --to ..\fresh-mart-app
   ```
2. In that folder: fill in `customer.json` (their API and website addresses), add `mark.png` (square,
   transparent background, 512 px or larger).
3. Create a **private** GitHub repository for it and push the folder.
4. In the repo's *Settings → Secrets and variables → Actions* add the secrets listed in its README (a read-only
   token for the core, their signing key and passwords).
5. Push to `main`. GitHub builds the `.aab` and `.apk` and keeps them under *Actions → Artifacts*.
6. Upload the `.aab` to their Play listing.

Also needed per customer, outside GitHub: their server (see `deployment/hostinger/prepare-grozi-api.sh`, which
takes `APP_NAME`, `DB_NAME`, `DB_USER`), their website, their Play account (best: theirs, with you added as a
user), and a backed-up signing key. **One key, one database and one app id per customer. Never share them.**

## Day to day

| What changed | Where you work | What happens |
| --- | --- | --- |
| Their logo, name, colours, address | their repo | commit to `main`, a new build appears |
| A feature or bug fix for everyone | the core repo | commit, then tag a version, e.g. `v1.1.0` |
| Move a customer to the new core version | their repo | change `core.ref` to the new tag, commit, test the build |
| Raise the Play version number | their repo | increase the number after `+` in `version` |

Customers are moved to a new core version one at a time, when you choose. Test on your own customer first.

## Building on your own computer

```powershell
node tools/customer.mjs build --dir ..\fresh-mart-app --out ..\fresh-mart-app\dist --debug   # test APK, no key needed
node tools/customer.mjs build --dir ..\fresh-mart-app --out ..\fresh-mart-app\dist           # signed; needs the key
```
A signed build reads `key.properties` in their folder, or the `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` variables. The build works in a
throwaway copy (`.customer-builds/`), so the core and other customers are never touched.

## Quick local customers (this `customers/` folder)

For trying things out without a GitHub repo, a customer can also live in `customers/<name>/`
(`node tools/customer.mjs new`, `check`, `build <name>`, `list`). Use customer repos for real customers.

## Not covered yet

- The **website** (Next.js) still builds as Grozi; building it per customer needs the same treatment.
- Store colours (theme) are set by each customer in their own admin panel, since each has its own database.
- The core repo must be on GitHub, with version tags, before a customer repo can build from it.
