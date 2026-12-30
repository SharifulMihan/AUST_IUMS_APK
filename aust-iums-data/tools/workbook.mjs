import readXlsxFile from 'read-excel-file/node';
import { headers } from './tables.mjs';

export async function readWorkbook(file) {
  const tables = {};
  for (const sheet of Object.keys(headers))
    tables[sheet] = await readXlsxFile(file, { sheet, trim: false });
  return tables;
}
export { compile } from './compile.mjs';
