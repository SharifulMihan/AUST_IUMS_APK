// Uploads the staged private Admin APK bundle from
// `admin_app/build/vercel_blob_upload/admin/` into private Vercel Blob storage
// (`aust-iums-admin-apks`) using `vercel blob put --access private --force`.
//
// Requires BLOB_READ_WRITE_TOKEN in the environment (or an authenticated Vercel CLI).
// Never hardcodes or logs token values.
//
// Usage:
//   node tool/publish_admin_blob.mjs
import { execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';

const STAGE_DIR = resolve('admin_app/build/vercel_blob_upload/admin');

const FILES = [
  {
    file: 'IUMS-Admin-arm64-v8a.apk',
    pathname: 'admin/IUMS-Admin-arm64-v8a.apk',
    contentType: 'application/vnd.android.package-archive',
  },
  {
    file: 'IUMS-Admin-armeabi-v7a.apk',
    pathname: 'admin/IUMS-Admin-armeabi-v7a.apk',
    contentType: 'application/vnd.android.package-archive',
  },
  {
    file: 'IUMS-Admin-x86_64.apk',
    pathname: 'admin/IUMS-Admin-x86_64.apk',
    contentType: 'application/vnd.android.package-archive',
  },
  {
    file: 'admin-latest.json',
    pathname: 'admin/admin-latest.json',
    contentType: 'application/json; charset=utf-8',
  },
];

for (const entry of FILES) {
  const fullPath = resolve(STAGE_DIR, entry.file);
  if (!existsSync(fullPath)) {
    console.error(`Missing staged file: ${fullPath}`);
    console.error('Run `dart run tool/generate_admin_release_manifest.dart` first.');
    process.exit(1);
  }
}

const npxCmd = process.platform === 'win32' ? 'npx.cmd' : 'npx';
const hasToken = Boolean(process.env.BLOB_READ_WRITE_TOKEN?.trim());
console.log(
  hasToken
    ? 'Using BLOB_READ_WRITE_TOKEN from environment.'
    : 'No BLOB_READ_WRITE_TOKEN set; using current Vercel CLI auth.',
);

function quoteWindowsArg(arg) {
  if (/^[\w./:@=-]+$/.test(arg)) return arg;
  return `"${arg.replace(/"/g, '""')}"`;
}

for (const entry of FILES) {
  const fullPath = resolve(STAGE_DIR, entry.file);
  console.log(`Uploading ${entry.pathname} (private)...`);
  const args = [
    '--yes',
    'vercel',
    'blob',
    'put',
    fullPath,
    '--access',
    'private',
    '--force',
    '--pathname',
    entry.pathname,
    '--content-type',
    entry.contentType,
  ];
  if (process.platform === 'win32') {
    const commandLine = [npxCmd, ...args].map(quoteWindowsArg).join(' ');
    execFileSync('cmd.exe', ['/d', '/s', '/c', commandLine], {
      stdio: 'inherit',
      env: process.env,
      windowsVerbatimArguments: true,
    });
  } else {
    execFileSync(npxCmd, args, {
      stdio: 'inherit',
      env: process.env,
    });
  }
}

console.log('Done. Private Admin v* APKs and admin-latest.json are live in Vercel Blob.');
