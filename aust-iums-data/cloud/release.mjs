import { compile } from '../tools/compile.mjs';
import { headers } from '../tools/columns.mjs';

const encoder = new TextEncoder();
export async function digest(bytes) {
  return [...new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))]
    .map((x) => x.toString(16).padStart(2, '0'))
    .join('');
}
export const ranges = Object.entries(headers).map(
  ([name, cols]) => name + '!A1:' + String.fromCharCode(64 + cols.length),
);
export function tablesFromApi(ranges) {
  return Object.fromEntries(
    Object.keys(headers).map((name, i) => {
      const rows = ranges[i]?.values;
      if (!rows?.length) throw Error('Missing ' + name);
      return [name, rows.filter((r) => r.some((v) => String(v).trim()))];
    }),
  );
}
export async function release(previous, tables) {
  const keys = tables.Settings.slice(1).map((row) => row[0]);
  if (
    keys.length !== 7 ||
    new Set(keys).size !== 7 ||
    ![
      'Term ID',
      'Term label',
      'Calendar reference',
      'Holiday year',
      'Holiday title',
      'Holiday reference',
      'Minimum app version',
    ].every((k) => keys.includes(k))
  ) {
    throw Error('Invalid settings keys');
  }
  for (const rows of Object.values(tables)) {
    if (
      rows.some((row) =>
        row.some((v) =>
          /^#(REF!|N\/A|DIV\/0!|VALUE!|ERROR!|NAME\?|NUM!|NULL!)$/.test(v),
        ),
      )
    )
      throw Error('Fix Sheet formula errors before publishing');
  }
  const { data, ...meta } = compile(tables);
  const { currentTermId, minAppVersion, syncWindows } = meta;
  if (
    !/^[a-z0-9_-]{3,24}$/.test(currentTermId) ||
    !/^\d+\.\d+\.\d+$/.test(minAppVersion) ||
    syncWindows.some((w) => !w.reason || w.reason.length > 40)
  )
    throw Error('Invalid settings or sync window');
  for (const dept of data.routine.departments) {
    if (
      !dept.program.trim() ||
      !dept.term.trim() ||
      !/^[-A-Za-z0-9]{2,10}$/.test(dept.code) ||
      dept.semesters.some(
        (s) => s.year < 1 || s.year > 5 || s.semester < 1 || s.semester > 3,
      )
    )
      throw Error('Invalid department or semester');
  }
  for (const list of [data.calendar.events, data.holidays.holidays]) {
    if (
      !list.length ||
      list.some(
        (x) =>
          !x.id.trim() ||
          !(x.name ?? x.title).trim() ||
          !(x.dateLabel ?? x.dateRangeLabel).trim(),
      )
    )
      throw Error('Incomplete calendar or holidays');
  }
  if (
    data.holidays.year < 2024 ||
    data.holidays.year > 2100 ||
    data.calendar.events.some((x) => !x.shortTitle.trim()) ||
    data.holidays.holidays.some(
      (x) => !x.dayLabel.trim() || !x.dayBadge.trim() || !x.monthShort.trim(),
    ) ||
    !data.calendar.termLabel?.trim() ||
    !data.holidays.title?.trim() ||
    !data.routine.departments.length
  )
    throw Error('Missing term or dataset');
  const files = {},
    assets = [];
  let changed = Object.keys(meta).some(
    (k) => JSON.stringify(meta[k]) !== JSON.stringify(previous[k]),
  );
  for (const [key, value] of Object.entries(data)) {
    const body = JSON.stringify(value) + '\n';
    const bytes = encoder.encode(body);
    if (bytes.length > 1900000) throw Error('Dataset too large: ' + key);
    const sha256 = await digest(bytes);
    const old = previous.files[key];
    const path = key + '/' + sha256 + '.json';
    const different = old.sha256 !== sha256;
    files[key] = { path, version: old.version + Number(different), sha256 };
    assets.push({ path, body, different });
    changed ||= different;
  }
  const manifest = changed
    ? { schemaVersion: 1, ...meta, files, updatedAt: new Date().toISOString() }
    : previous;
  return { manifest, assets, changed };
}
