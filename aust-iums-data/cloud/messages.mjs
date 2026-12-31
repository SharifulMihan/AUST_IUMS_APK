// Only literal text from Messages A:C is public. Read with FORMULA rendering
// so a formula cannot accidentally publish values from other tabs.
export function encodeMessages(values) {
  if (JSON.stringify(values?.[0]) !== JSON.stringify(['Occasion', 'Title', 'Message'])) {
    throw Error('Check Messages headers');
  }
  const rows = [];
  const groups = new Set();
  for (const [index, cells] of values.entries()) {
    if (!index || cells.every(v => !String(v).trim())) continue;
    if (cells.length !== 3 || cells.some((v, i) =>
      typeof v !== 'string' || !v.trim() || v.trim().startsWith('=') ||
      v.trim().length > [160, 100, 300][i])) {
      throw Error('Check Messages row ' + (index + 1));
    }
    const row = cells.map(v => v.trim());
    groups.add(row[0]);
    rows.push(row);
  }
  for (const key of ['After class', 'Thursday', 'Friday', 'Saturday', 'Other holiday']) {
    if (!groups.has(key)) throw Error('Missing Messages group ' + key);
  }
  const body = JSON.stringify({ schema: 1, rows });
  if (body.length > 256000) throw Error('Messages too large');
  return body;
}
