// Kept as the local/CI validation entry point. Only the Worker can publish.
// Uploading a static snapshot here would replace the live Pages reader.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';
import Ajv from 'ajv';
import { release } from '../cloud/release.mjs';
import { readWorkbook } from './workbook.mjs';
import { seed } from './tables.mjs';

const arg = process.argv[2];
if (process.argv.some((v) => v === '--publish' || v === '--download')) {
  throw Error(
    'Publishing now runs automatically in Cloudflare. Edit Google Sheets directly.',
  );
}
const file = arg && resolve(arg);
process.chdir(fileURLToPath(new URL('../', import.meta.url)));
const read = (name) => JSON.parse(readFileSync(name, 'utf8'));
const result = await release(
  read('manifest.json'),
  file ? await readWorkbook(file) : seed(),
);
const ajv = new Ajv();
function validate(name, value) {
  if (!ajv.validate(read('schemas/' + name + '.schema.json'), value)) {
    throw Error(name + ' ' + ajv.errorsText());
  }
}
validate('manifest', result.manifest);
for (const asset of result.assets) {
  const key = asset.path.split('/')[0];
  if (key !== 'bus') validate(key, JSON.parse(asset.body));
}
console.log('Validation passed. No upload.');
