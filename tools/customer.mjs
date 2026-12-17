#!/usr/bin/env node
/**
 * One command per customer app. Run from the repository root:
 *
 *   node tools/customer.mjs new <slug> "<Store name>" <com.their.app>   start a customer from the template
 *   node tools/customer.mjs check <slug>                                 check the customer's files
 *   node tools/customer.mjs build <slug> [--aab] [--apk] [--debug] [--bump]
 *   node tools/customer.mjs build --dir <customer-repo-folder> --out <folder> [--aab] [--apk] [--debug]
 *   node tools/customer.mjs scaffold <slug> "<Store name>" <com.their.app> --core <owner/repo> --ref <tag> --to <folder>
 *   node tools/customer.mjs web <slug | --dir folder> [--out folder]     the website, as a zip for hPanel
 *   node tools/customer.mjs list                                         every customer and its last build
 *
 * --dir builds a customer that lives in its own repository (see customer-template/). Their signing key
 * comes from key.properties in that folder, or from the ANDROID_KEYSTORE_BASE64 / ANDROID_KEYSTORE_PASSWORD /
 * ANDROID_KEY_ALIAS / ANDROID_KEY_PASSWORD variables (GitHub secrets in CI).
 *
 * The build works in a throwaway copy under .customer-builds/<slug>, so the Grozi code and the other
 * customers' files are never touched. Finished files land in releases/<slug>/<version>/.
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync, cpSync, rmSync, readdirSync, copyFileSync, appendFileSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve, dirname, isAbsolute } from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const CUSTOMERS = join(ROOT, 'customers');
const die = (m) => { console.error('\nSTOP: ' + m + '\n'); process.exit(1); };
const log = (m) => console.log('==> ' + m);

const readJson = (p) => JSON.parse(readFileSync(p, 'utf8'));
const dartStr = (v) => String(v).replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '\\$');

function customerDir(slug) {
  if (!slug || !/^[a-z0-9][a-z0-9-]*$/.test(slug) || slug.startsWith('_')) die('Give the customer a short name using only a-z, 0-9 and dashes, e.g. fresh-mart.');
  return join(CUSTOMERS, slug);
}

function load(slug) {
  const dir = customerDir(slug);
  const file = join(dir, 'customer.json');
  if (!existsSync(file)) die(`No ${file}. Create the customer first: node tools/customer.mjs new ${slug} "Store name" com.their.app`);
  return { dir, file, c: readJson(file) };
}

const hasSigning = (dir) => existsSync(join(dir, 'key.properties')) || Boolean(process.env.ANDROID_KEYSTORE_BASE64 && process.env.ANDROID_KEYSTORE_PASSWORD && process.env.ANDROID_KEY_ALIAS && process.env.ANDROID_KEY_PASSWORD);

function problems(dir, c, { forRelease }) {
  const p = [];
  if (!c.name || /Customer Store Name/.test(c.name)) p.push('name is not filled in');
  if (!/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/.test(c.applicationId || '')) p.push('applicationId must look like com.their.app (lowercase, at least two parts)');
  if (c.applicationId === 'in.haatvia.food' || c.applicationId === 'in.haatvia.shop') p.push('applicationId is the Grozi/Haatvia one; each customer needs their own');
  if (/CHANGE-ME|customer-domain\.com/.test(JSON.stringify(c))) p.push('customer.json still has template placeholders (CHANGE-ME / customer-domain.com)');
  if (!/^https:\/\//.test(c.apiBase || '')) p.push('apiBase must be an https:// address (their own API)');
  if (!/^\d+\.\d+\.\d+\+\d+$/.test(c.version || '')) p.push('version must look like 1.0.0+1 (name+build number)');
  if (!existsSync(join(dir, 'mark.png'))) p.push('mark.png (their logo, square, transparent background, at least 512 px) is missing');
  if (forRelease && !hasSigning(dir)) p.push('signing key is missing: add key.properties to their folder, or set ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD');
  return p;
}

function run(cmd, args, opts = {}) {
  const r = spawnSync(cmd, args, { stdio: 'inherit', shell: process.platform === 'win32', ...opts });
  if (r.status !== 0) die(`${cmd} ${args.slice(0, 2).join(' ')} failed (exit ${r.status}).`);
}

function flutterCmd() {
  if (process.env.FLUTTER) return process.env.FLUTTER;
  const r = spawnSync(process.platform === 'win32' ? 'where' : 'which', ['flutter'], { encoding: 'utf8', shell: true });
  if (r.status === 0) return 'flutter';
  const known = 'E:\\flutter\\flutter_windows_3.41.8-stable\\flutter\\bin\\flutter.bat';
  return existsSync(known) ? `"${known}"` : die('Flutter was not found. Put it on PATH or set the FLUTTER variable to its flutter.bat.');
}

// ─── new ────────────────────────────────────────────────────────────────────────
function cmdNew([slug, name, appId]) {
  const dir = customerDir(slug);
  if (!name || !appId) die('Usage: node tools/customer.mjs new <slug> "<Store name>" <com.their.app>');
  if (existsSync(dir)) die(`${dir} already exists.`);
  cpSync(join(CUSTOMERS, '_template'), dir, { recursive: true });
  const c = readJson(join(dir, 'customer.json'));
  c.slug = slug; c.name = name; c.applicationId = appId;
  writeFileSync(join(dir, 'customer.json'), JSON.stringify(c, null, 2) + '\n');
  console.log(`Created customers/${slug}/customer.json.\nNext: fill in the addresses, add mark.png, then: node tools/customer.mjs check ${slug}`);
}

// ─── scaffold ───────────────────────────────────────────────────────────────────
// Makes the files for a new customer repository (customer.json, logo slot, workflow, README).
function cmdScaffold(args) {
  const [slug, name, appId] = args.filter((a, i) => !a.startsWith('--') && !(args[i - 1] || '').startsWith('--'));
  const core = option(args, '--core');
  const ref = option(args, '--ref');
  const to = option(args, '--to');
  if (!slug || !name || !appId || !core || !ref || !to) die('Usage: node tools/customer.mjs scaffold <slug> "<Store name>" <com.their.app> --core <owner/core-repo> --ref <tag> --to <new folder>');
  if (!/^[a-z0-9][a-z0-9-]*$/.test(slug)) die('Give the customer a short name using only a-z, 0-9 and dashes.');
  if (!/^[\w.-]+\/[\w.-]+$/.test(core)) die('--core must look like owner/repository.');
  const dest = resolve(to);
  if (existsSync(dest) && readdirSync(dest).length) die(`${dest} is not empty.`);
  cpSync(join(ROOT, 'customer-template'), dest, { recursive: true });
  const c = readJson(join(CUSTOMERS, '_template', 'customer.json'));
  c.slug = slug; c.name = name; c.applicationId = appId;
  const out = { core: { repo: core, ref }, ...c };
  writeFileSync(join(dest, 'customer.json'), JSON.stringify(out, null, 2) + '\n');
  const readme = join(dest, 'README.md');
  writeFileSync(readme, readFileSync(readme, 'utf8').replace(/__NAME__/g, name));
  console.log(`Created ${dest}\nNext: fill in customer.json, add mark.png, create a PRIVATE GitHub repository, add the secrets listed in README.md, push.`);
}

// ─── check ──────────────────────────────────────────────────────────────────────
function cmdCheck([slug]) {
  const { dir, c } = load(slug);
  const p = problems(dir, c, { forRelease: true });
  if (p.length) { console.log(`customers/${slug} is not ready:\n - ` + p.join('\n - ')); process.exit(1); }
  console.log(`customers/${slug} is ready to build.`);
}

// ─── build ──────────────────────────────────────────────────────────────────────
function brandFields(slug, c) {
  const b = c.brand || {};
  const name = c.name;
  const initials = (b.logoInitials || name.split(/\s+/).map((w) => w[0]).join('').slice(0, 2)).toUpperCase();
  const legal = b.legalEntity || name;
  const domain = b.domain || (c.webBase || '').replace(/^https?:\/\//, '').replace(/\/.*$/, '');
  return {
    id: slug, name, nameUpper: name.toUpperCase(), nameDisplay: b.nameDisplay || name, nameAccent: b.nameAccent ?? '',
    logoInitials: initials, tagline: (c.tagline || '').toUpperCase(), appStoreName: `${name} App Store`, devDomain: domain,
    legalEntity: legal, domain, supportEmail: b.supportEmail || '', grievanceOfficer: b.grievanceOfficer || `Grievance Officer, ${legal}`,
    walletName: b.walletName || `${name} Wallet`, loyaltyName: b.loyaltyName || `${name} Points`, responseLabel: b.responseLabel || `${name} Response`,
    storageNamespace: b.storageNamespace || slug,
    ...(b.editionLabel !== undefined ? { editionLabel: b.editionLabel } : {}),
  };
}

function replaceOnce(text, pattern, replacement, what) {
  if (!pattern.test(text)) die(`Could not find ${what} in the app to change. The app's files have changed shape; update tools/customer.mjs.`);
  return text.replace(pattern, replacement);
}

// On Windows Gradle's background process can keep the working copy's files open for a while. A copy that
// cannot be deleted yet is only a warning: the finished files are already safe in the output folder, and the next
// build removes stale copies once Gradle has let go of them. (Gradle is deliberately not stopped here: it may
// be serving other builds on this computer.)
function tidy(work) {
  try {
    rmSync(work, { recursive: true, force: true, maxRetries: 10, retryDelay: 500 });
  } catch (e) {
    console.warn(`(could not delete ${work} yet: ${e.code}; it is safe to delete later)`);
  }
}

function option(args, name) {
  const i = args.indexOf(name);
  return i === -1 ? undefined : args[i + 1];
}

function cmdBuild(args) {
  const folder = option(args, '--dir');
  const outOpt = option(args, '--out');
  const flags = args.filter((a, i) => a.startsWith('--') || !(args[i - 1] || '').startsWith('--dir') && !(args[i - 1] || '').startsWith('--out'));
  let dir, file, c, slug;
  if (folder) {
    dir = resolve(folder); file = join(dir, 'customer.json');
    if (!existsSync(file)) die(`No customer.json in ${dir}.`);
    c = readJson(file); slug = c.slug;
    if (!/^[a-z0-9][a-z0-9-]*$/.test(slug || '')) die('customer.json needs a "slug" of a-z, 0-9 and dashes.');
  } else {
    slug = flags.find((a) => !a.startsWith('--'));
    ({ dir, file, c } = load(slug));
  }
  const debug = flags.includes('--debug');
  const want = { aab: flags.includes('--aab'), apk: flags.includes('--apk') };
  if (!want.aab && !want.apk) { want.aab = !debug; want.apk = true; }
  if (debug) want.aab = false;

  if (flags.includes('--bump')) {
    const [name, build] = c.version.split('+');
    c.version = `${name}+${Number(build) + 1}`;
    writeFileSync(file, JSON.stringify(c, null, 2) + '\n');
    log(`version bumped to ${c.version}`);
  }

  const p = problems(dir, c, { forRelease: !debug });
  if (p.length) die(`customers/${slug} is not ready:\n - ` + p.join('\n - '));

  const base = join(ROOT, '.customer-builds');
  if (existsSync(base)) for (const d of readdirSync(base)) { try { rmSync(join(base, d), { recursive: true, force: true }); } catch { /* still locked: leave it */ } }
  let work = join(base, slug);
  if (existsSync(work)) work = join(base, `${slug}-${Date.now()}`);
  log(`fresh working copy: ${work}`);
  mkdirSync(work, { recursive: true });
  const skip = /[\\/](build|\.dart_tool|\.gradle|\.idea|node_modules)([\\/]|$)/;
  cpSync(join(ROOT, 'marketplace_app'), join(work, 'marketplace_app'), { recursive: true, filter: (src) => !skip.test(src) });
  const app = join(work, 'marketplace_app');

  log('applying the customer to the copy');
  const gradle = join(app, 'android', 'app', 'build.gradle.kts');
  writeFileSync(gradle, replaceOnce(readFileSync(gradle, 'utf8'), /applicationId = "[^"]+"/, `applicationId = "${c.applicationId}"`, 'applicationId'));
  const strings = join(app, 'android', 'app', 'src', 'main', 'res', 'values', 'strings.xml');
  const xml = c.name.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/'/g, "\\'");
  writeFileSync(strings, replaceOnce(readFileSync(strings, 'utf8'), /(<string name="app_name">)[^<]*(<\/string>)/, `$1${xml}$2`, 'app_name'));
  const pub = join(app, 'pubspec.yaml');
  writeFileSync(pub, replaceOnce(readFileSync(pub, 'utf8'), /^version: .*$/m, `version: ${c.version}`, 'version line'));
  const brandFile = join(app, 'lib', 'design', 'brand.g.dart');
  let dart = readFileSync(brandFile, 'utf8');
  for (const [k, v] of Object.entries(brandFields(slug, c))) {
    dart = replaceOnce(dart, new RegExp(`(static const String ${k} = ')[^\\n]*(';)`), () => `static const String ${k} = '${dartStr(v)}';`, `brand field ${k}`);
  }
  writeFileSync(brandFile, dart);
  copyFileSync(join(dir, 'mark.png'), join(app, 'assets', 'brand', 'grozi_mark.png'));
  const gsTarget = join(app, 'android', 'app', 'google-services.json');
  if (existsSync(join(dir, 'google-services.json'))) copyFileSync(join(dir, 'google-services.json'), gsTarget);
  else if (process.env.GOOGLE_SERVICES_JSON_BASE64) writeFileSync(gsTarget, Buffer.from(process.env.GOOGLE_SERVICES_JSON_BASE64, 'base64'));
  else rmSync(gsTarget, { force: true });
  rmSync(join(app, 'android', 'key.properties'), { force: true });
  if (existsSync(join(dir, 'key.properties'))) {
    const lines = readFileSync(join(dir, 'key.properties'), 'utf8').split(/\r?\n/).map((l) => {
      const m = l.match(/^storeFile=(.*)$/);
      if (!m) return l;
      const f = m[1].trim();
      return 'storeFile=' + (isAbsolute(f) ? f : resolve(dir, f)).replace(/\\/g, '/');
    });
    writeFileSync(join(app, 'android', 'key.properties'), lines.join('\n'));
  } else if (!debug && hasSigning(dir)) {
    const jks = join(work, 'upload-key.jks');
    writeFileSync(jks, Buffer.from(process.env.ANDROID_KEYSTORE_BASE64, 'base64'));
    writeFileSync(join(app, 'android', 'key.properties'), [
      `storeFile=${jks.replace(/\\/g, '/')}`, `storePassword=${process.env.ANDROID_KEYSTORE_PASSWORD}`,
      `keyAlias=${process.env.ANDROID_KEY_ALIAS}`, `keyPassword=${process.env.ANDROID_KEY_PASSWORD}`].join('\n'));
  }

  log('icons and store images from their logo');
  const brandJson = join(work, 'brand.json');
  writeFileSync(brandJson, JSON.stringify({ name: c.name, tagline: c.tagline, background: c.background, featureBackground: c.featureBackground, mark: resolve(dir, 'mark.png') }));
  mkdirSync(join(work, 'public', 'brand'), { recursive: true });
  copyFileSync(join(dir, 'mark.png'), join(work, 'public', 'brand', 'grozi-mark.png'));
  run('python', ['tools/make_brand_assets.py'], { cwd: app, env: { ...process.env, BRAND_JSON: brandJson } });

  const flutter = flutterCmd();
  const defines = [`--dart-define=API_BASE=${c.apiBase}`, `--dart-define=WEB_BASE=${c.webBase || ''}`];
  if (c.googleServerClientId) defines.push(`--dart-define=GOOGLE_SERVER_CLIENT_ID=${c.googleServerClientId}`);
  if (c.googleWebClientId) defines.push(`--dart-define=GOOGLE_WEB_CLIENT_ID=${c.googleWebClientId}`);

  log('flutter pub get');
  run(flutter, ['pub', 'get'], { cwd: app });

  const out = outOpt ? resolve(outOpt) : join(ROOT, 'releases', slug, c.version.replace('+', '-'));
  mkdirSync(out, { recursive: true });
  const built = [];
  if (want.aab) {
    log('building the app bundle for Play (.aab)');
    run(flutter, ['build', 'appbundle', '--release', ...defines], { cwd: app });
    copyFileSync(join(app, 'build', 'app', 'outputs', 'bundle', 'release', 'app-release.aab'), join(out, `${slug}-${c.version.replace('+', '-')}.aab`));
    built.push('aab');
  }
  if (want.apk) {
    log(debug ? 'building a debug APK' : 'building the release APK');
    run(flutter, ['build', 'apk', debug ? '--debug' : '--release', ...defines], { cwd: app });
    const apk = join(app, 'build', 'app', 'outputs', 'flutter-apk', debug ? 'app-debug.apk' : 'app-release.apk');
    copyFileSync(apk, join(out, `${slug}-${c.version.replace('+', '-')}${debug ? '-debug' : ''}.apk`));
    built.push(debug ? 'debug apk' : 'apk');
  }
  if (!folder) appendFileSync(join(dir, 'builds.log'), `${new Date().toISOString()}  ${c.version}  ${c.applicationId}  ${built.join('+')}  api=${c.apiBase}\n`);
  tidy(work);
  log(`done: ${out}`);
}

// ─── web ────────────────────────────────────────────────────────────────────────
// The website as this customer's: a throwaway copy with their name, logo, colours and API address, zipped
// for upload to hPanel (Websites → their site → Node.js app). Nothing in the core is changed.
const WEB_PARTS = ['app', 'components', 'lib', 'packages', 'public', 'data', 'package.json', 'package-lock.json', 'next.config.js', 'jsconfig.json', 'postcss.config.js'];

function darker(hex, f = 0.82) {
  return '#' + [1, 3, 5].map((i) => Math.round(parseInt(hex.slice(i, i + 2), 16) * f).toString(16).padStart(2, '0')).join('').toUpperCase();
}

function edit(file, pattern, replacement, what) {
  writeFileSync(file, replaceOnce(readFileSync(file, 'utf8'), pattern, replacement, what));
}

// Visible "Grozi" / "Haatvia" text in the pages becomes the customer's name (capitalised words only, so
// storage keys and event names such as haatvia_cart are left alone).
function renameIn(path, name, appId) {
  if (statSync(path).isDirectory()) { for (const n of readdirSync(path)) renameIn(join(path, n), name, appId); return; }
  if (!/\.(js|jsx|mjs|json|txt)$/.test(path)) return;
  const before = readFileSync(path, 'utf8');
  const after = before.replace(/\b(Grozi|Haatvia)\b/g, () => name).replace(/\bGROZI\b/g, () => name.toUpperCase()).replace(/in\.haatvia\.food/g, () => appId);
  if (after !== before) writeFileSync(path, after);
}

function cmdWeb(args) {
  const folder = option(args, '--dir');
  const outOpt = option(args, '--out');
  let dir, c, slug;
  if (folder) {
    dir = resolve(folder);
    if (!existsSync(join(dir, 'customer.json'))) die(`No customer.json in ${dir}.`);
    c = readJson(join(dir, 'customer.json')); slug = c.slug;
    customerDir(slug); // validates the short name
  } else {
    slug = args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--out');
    ({ dir, c } = load(slug));
  }
  const p = problems(dir, c, { forRelease: false });
  if (!c.brand?.supportEmail) p.push('brand.supportEmail is empty; their privacy and contact pages need an address (never leave yours there)');
  if (p.length) die(`customers/${slug} is not ready:\n - ` + p.join('\n - '));
  const name = c.name.replace(/'/g, '’').replace(/["`\\<>{}$]/g, '');
  const theme = c.theme || {};

  const work = join(ROOT, '.customer-builds', `${slug}-web`);
  rmSync(work, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 });
  mkdirSync(work, { recursive: true });
  log(`fresh working copy: ${work}`);
  for (const part of WEB_PARTS) if (existsSync(join(ROOT, part))) cpSync(join(ROOT, part), join(work, part), { recursive: true, filter: (src) => !/[\\/](node_modules|\.next|dist)([\\/]|$)/.test(src) });

  log('applying the customer to the copy');
  const brand = join(work, 'packages', 'brand', 'index.js');
  const fields = brandFields(slug, { ...c, name });
  for (const k of ['name', 'nameUpper', 'nameDisplay', 'nameAccent', 'logoInitials', 'tagline', 'appStoreName', 'devDomain', 'legalEntity', 'domain', 'supportEmail', 'grievanceOfficer', 'walletName', 'loyaltyName', 'responseLabel']) {
    edit(brand, new RegExp(`^(  ${k}: )'[^']*'`, 'm'), (_, a) => `${a}'${String(fields[k]).replace(/['\\]/g, '')}'`, `brand ${k}`);
  }
  edit(join(work, 'lib', 'legal.js'), /(NEXT_PUBLIC_LEGAL_EMAIL \|\| )'[^']*'/, `$1'${c.brand.supportEmail}'`, 'legal email');
  edit(join(work, 'lib', 'legal.js'), /(NEXT_PUBLIC_LEGAL_SITE \|\| )'[^']*'/, `$1'${fields.domain}'`, 'legal site');
  const tokens = join(work, 'packages', 'tokens', 'src', 'tokens.js');
  if (theme.primary) edit(tokens, /(fresh: \{ soft: '#[0-9A-Fa-f]{6}', 500: )'#[0-9A-Fa-f]{6}', 600: '#[0-9A-Fa-f]{6}'/, (_, a) => `${a}'${theme.primary}', 600: '${darker(theme.primary)}'`, 'primary colour');
  if (theme.highlight) edit(tokens, /(sun: +\{ 400: )'#[0-9A-Fa-f]{6}', 500: '#[0-9A-Fa-f]{6}'/, (_, a) => `${a}'${theme.highlight}', 500: '${darker(theme.highlight, 0.92)}'`, 'highlight colour');
  if (theme.primary) edit(join(work, 'public', 'manifest.json'), /("theme_color": )"[^"]*"/, `$1"${theme.primary}"`, 'theme colour');

  for (const part of ['app', 'components', 'lib', join('packages', 'brand'), join('public', 'manifest.json'), join('public', 'sw.js')]) {
    if (existsSync(join(work, part))) renameIn(join(work, part), name, c.applicationId);
  }

  const site = (c.webBase || `https://${fields.domain}`).replace(/\/+$/, '');
  const urls = ['/', '/search', '/about', '/contact', '/privacy', '/terms'].map((u) => `  <url><loc>${site}${u}</loc></url>`).join('\n');
  writeFileSync(join(work, 'public', 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`);
  writeFileSync(join(work, 'public', 'robots.txt'), `User-agent: *\nAllow: /\nDisallow: /admin\nSitemap: ${site}/sitemap.xml\n`);
  writeFileSync(join(work, '.env.production'), [
    `NEXT_PUBLIC_API_URL=${c.apiBase}`, `NEXT_PUBLIC_LEGAL_NAME=${name}`, `NEXT_PUBLIC_LEGAL_SITE=${fields.domain}`,
    `NEXT_PUBLIC_LEGAL_EMAIL=${c.brand.supportEmail}`, c.googleWebClientId ? `NEXT_PUBLIC_GOOGLE_CLIENT_ID=${c.googleWebClientId}` : ''].filter(Boolean).join('\n') + '\n');

  log('logo and icons');
  const tools = join(work, 'marketplace_app');
  cpSync(join(ROOT, 'marketplace_app', 'tools'), join(tools, 'tools'), { recursive: true });
  cpSync(join(ROOT, 'marketplace_app', 'assets', 'fonts'), join(tools, 'assets', 'fonts'), { recursive: true });
  const brandJson = join(work, 'brand.json');
  writeFileSync(brandJson, JSON.stringify({ name, tagline: c.tagline, background: c.background, featureBackground: c.featureBackground, mark: resolve(dir, 'mark.png') }));
  run('python', ['tools/make_brand_assets.py'], { cwd: tools, env: { ...process.env, BRAND_JSON: brandJson } });
  const art = (file, fallback) => (existsSync(join(dir, file)) ? join(dir, file) : join(dir, fallback));
  copyFileSync(join(dir, 'mark.png'), join(work, 'public', 'brand', 'grozi-mark.png'));
  copyFileSync(art('wordmark.png', 'mark.png'), join(work, 'public', 'brand', 'grozi-wordmark.png'));
  copyFileSync(art('logo-full.png', 'mark.png'), join(work, 'public', 'brand', 'grozi-logo.png'));
  rmSync(tools, { recursive: true, force: true });
  rmSync(brandJson, { force: true });

  if (args.includes('--check')) {
    // A trial build with exactly the versions the server will install (package-lock), in the copy itself.
    log('trial build: installing the locked packages in the copy');
    run('npm', ['ci', '--no-audit', '--no-fund'], { cwd: work });
    run('npm', ['run', 'build'], { cwd: work });
    if (args.includes('--keep')) log(`trial build kept in ${work}`);
  }

  const out = outOpt ? resolve(outOpt) : join(ROOT, 'releases', slug, 'web');
  mkdirSync(out, { recursive: true });
  const zip = join(out, `${slug}-website.zip`);
  log('zipping');
  // Python writes the zip with forward slashes, which the Linux server needs.
  const script = 'import os,sys,zipfile\nw,z=sys.argv[1],sys.argv[2]\nskip={"node_modules",".next"}\n' +
    'with zipfile.ZipFile(z,"w",zipfile.ZIP_DEFLATED) as f:\n for r,d,fs in os.walk(w):\n  d[:]=[x for x in d if x not in skip and not os.path.islink(os.path.join(r,x))]\n' +
    '  if os.path.normcase(r)==os.path.normcase(os.path.join(w,"packages","tokens","dist")): continue\n  for n in fs:\n   p=os.path.join(r,n); f.write(p, os.path.relpath(p,w).replace(os.sep,"/"))\n';
  const zipper = join(ROOT, '.customer-builds', `zip-${slug}.py`);
  writeFileSync(zipper, script);
  const z = spawnSync('python', [zipper, work, zip], { stdio: 'inherit' });
  rmSync(zipper, { force: true });
  if (z.status !== 0) die('Could not write the zip.');
  log(`done: ${zip}`);
}

// ─── list ───────────────────────────────────────────────────────────────────────
function cmdList() {
  const dirs = readdirSync(CUSTOMERS).filter((d) => !d.startsWith('_') && statSync(join(CUSTOMERS, d)).isDirectory());
  if (!dirs.length) return console.log('No customers yet. Start one: node tools/customer.mjs new <slug> "<Store name>" <com.their.app>');
  const rows = dirs.map((d) => {
    const f = join(CUSTOMERS, d, 'customer.json');
    if (!existsSync(f)) return { customer: d, app: '(no customer.json)' };
    const c = readJson(f);
    const logf = join(CUSTOMERS, d, 'builds.log');
    const last = existsSync(logf) ? readFileSync(logf, 'utf8').trim().split('\n').pop().split('  ') : [];
    return { customer: d, name: c.name, appId: c.applicationId, version: c.version, lastBuilt: last[0] ? last[0].slice(0, 10) + ' ' + last[1] : 'never', api: c.apiBase };
  });
  console.table(rows);
}

const [cmd, ...rest] = process.argv.slice(2);
const commands = { new: cmdNew, scaffold: cmdScaffold, check: cmdCheck, build: cmdBuild, web: cmdWeb, list: cmdList };
if (!commands[cmd]) die('Commands: new, scaffold, check, build, web, list. See the top of tools/customer.mjs.');
commands[cmd](rest);
