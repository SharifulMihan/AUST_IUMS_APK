// Only literal text from Messages A:C and validated Scheduled A:J is public.
// Read formula values first so formulas cannot leak values from other tabs.

const MANDATORY_EVERGREEN_GROUPS = [
  'After class',
  'Thursday',
  'Friday',
  'Saturday',
  'Other holiday',
];

const SCHEDULED_HEADERS = [
  'id',
  'active',
  'schedule',
  'when',
  'time',
  'delivery',
  'title',
  'message',
  'style',
  'action',
];

const ALLOWED_ACTIONS = new Set([
  '/home',
  '/routine',
  '/all-routines',
  '/exams',
  '/quizzes',
  '/results',
  '/payments',
  '/notices',
  '/clubs',
  '/bus',
  '/holidays',
  '/notifications',
  '/settings',
  '/more',
]);

const ALLOWED_STYLES = new Set(['normal', 'important', 'celebration']);
const ID_RE = /^[a-z0-9_-]{2,48}$/;
const ISO_DATE_RE = /^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$/;
const TIME_24_RE = /^(\d{1,2}):(\d{2})$/;
const TIME_12_RE = /^(\d{1,2}):(\d{2})\s*(am|pm)$/i;
const SHEETS_EPOCH_UTC = Date.UTC(1899, 11, 30);
const MS_PER_DAY = 86400000;
const MAX_PAYLOAD_BYTES = 256000;
const MAX_DATE_RANGE_DAYS = 60;

const DAY_TOKENS = {
  mon: [1],
  monday: [1],
  tue: [2],
  tues: [2],
  tuesday: [2],
  wed: [3],
  wednesday: [3],
  thu: [4],
  thur: [4],
  thurs: [4],
  thursday: [4],
  fri: [5],
  friday: [5],
  sat: [6],
  saturday: [6],
  sun: [7],
  sunday: [7],
  daily: [1, 2, 3, 4, 5, 6, 7],
  'every day': [1, 2, 3, 4, 5, 6, 7],
  everyday: [1, 2, 3, 4, 5, 6, 7],
  weekdays: [1, 2, 3, 4, 7],
  'class days': [1, 2, 3, 4, 7],
  weekend: [5, 6],
  weekends: [5, 6],
};

function isFormula(value) {
  return typeof value === 'string' && value.trim().startsWith('=');
}

function asCellText(formulaCell, formattedCell) {
  const preferred = formattedCell !== undefined && formattedCell !== null
    ? formattedCell
    : formulaCell;
  if (preferred === undefined || preferred === null) return '';
  return String(preferred).trim();
}

function pad2(n) {
  return String(n).padStart(2, '0');
}

function formatUtcDate(ms) {
  const dt = new Date(ms);
  return `${dt.getUTCFullYear()}-${pad2(dt.getUTCMonth() + 1)}-${pad2(dt.getUTCDate())}`;
}

function parseIsoDate(rawFormula, rawFormatted, rowLabel) {
  if (
    typeof rawFormula === 'number' &&
    Number.isFinite(rawFormula) &&
    rawFormula > 20000 &&
    rawFormula < 100000
  ) {
    return formatUtcDate(SHEETS_EPOCH_UTC + Math.round(rawFormula) * MS_PER_DAY);
  }
  const text = asCellText(rawFormula, rawFormatted);
  const match = ISO_DATE_RE.exec(text);
  if (!match) {
    throw Error(`${rowLabel}: invalid date "${text}" (use YYYY-MM-DD)`);
  }
  const y = Number(match[1]);
  const m = Number(match[2]);
  const d = Number(match[3]);
  const dt = new Date(Date.UTC(y, m - 1, d));
  if (
    dt.getUTCFullYear() !== y ||
    dt.getUTCMonth() !== m - 1 ||
    dt.getUTCDate() !== d
  ) {
    throw Error(`${rowLabel}: invalid calendar date "${text}"`);
  }
  return `${y}-${pad2(m)}-${pad2(d)}`;
}

function parseActive(text, rowLabel) {
  const lower = text.toLowerCase();
  if (['yes', 'true', '1'].includes(lower)) return true;
  if (['no', 'false', '0'].includes(lower)) return false;
  throw Error(`${rowLabel}: invalid Active "${text}" (use Yes or No)`);
}

function parseScheduleType(text, rowLabel) {
  const lower = text.toLowerCase().replace(/\s+/g, ' ');
  if (['date', 'dates'].includes(lower)) return 'date';
  if (['date range', 'date_range', 'range'].includes(lower)) return 'date_range';
  if (['days', 'day', 'weekly'].includes(lower)) return 'days';
  throw Error(`${rowLabel}: invalid Schedule "${text}" (use Date, Date Range, or Days)`);
}

function parseDelivery(text, rowLabel) {
  const lower = text.toLowerCase().replace(/\s+/g, ' ');
  if (['notification', 'notification only', 'notification_only', 'notif'].includes(lower)) {
    return 'notification';
  }
  if (['home card', 'home_card', 'card', 'card only', 'home'].includes(lower)) {
    return 'home_card';
  }
  if (['both', 'notification and card'].includes(lower)) {
    return 'both';
  }
  throw Error(`${rowLabel}: invalid Delivery "${text}" (use Notification, Home Card, or Both)`);
}

function parseTime(rawFormula, rawFormatted, delivery, rowLabel) {
  const text = asCellText(rawFormula, rawFormatted);
  if (
    (rawFormula === undefined || rawFormula === null || rawFormula === '') &&
    text === ''
  ) {
    return delivery === 'home_card' ? null : '09:00';
  }
  if (
    typeof rawFormula === 'number' &&
    Number.isFinite(rawFormula) &&
    rawFormula >= 0 &&
    rawFormula < 1
  ) {
    const totalMinutes = Math.round(rawFormula * 1440) % 1440;
    return `${pad2(Math.floor(totalMinutes / 60))}:${pad2(totalMinutes % 60)}`;
  }
  const m24 = TIME_24_RE.exec(text);
  if (m24) {
    const h = Number(m24[1]);
    const min = Number(m24[2]);
    if (h >= 0 && h <= 23 && min >= 0 && min <= 59) {
      return `${pad2(h)}:${pad2(min)}`;
    }
    throw Error(`${rowLabel}: invalid Time "${text}"`);
  }
  const m12 = TIME_12_RE.exec(text);
  if (m12) {
    let h = Number(m12[1]);
    const min = Number(m12[2]);
    const meridiem = m12[3].toLowerCase();
    if (h >= 1 && h <= 12 && min >= 0 && min <= 59) {
      if (meridiem === 'am' && h === 12) h = 0;
      else if (meridiem === 'pm' && h !== 12) h += 12;
      return `${pad2(h)}:${pad2(min)}`;
    }
    throw Error(`${rowLabel}: invalid Time "${text}"`);
  }
  throw Error(`${rowLabel}: invalid Time "${text}" (use HH:MM)`);
}

function parseWhen(schedule, rawFormula, rawFormatted, rowLabel) {
  if (schedule === 'date') {
    if (typeof rawFormula === 'number') {
      return {
        dates: [parseIsoDate(rawFormula, rawFormatted, rowLabel)],
        startDate: null,
        endDate: null,
        days: [],
      };
    }
    const text = asCellText(rawFormula, rawFormatted);
    const parts = text.split(',').map((s) => s.trim()).filter(Boolean);
    if (!parts.length) {
      throw Error(`${rowLabel}: empty When for Date`);
    }
    const dates = [...new Set(parts.map((p) => parseIsoDate(null, p, rowLabel)))].sort();
    return { dates, startDate: null, endDate: null, days: [] };
  }

  if (schedule === 'date_range') {
    const text = asCellText(rawFormula, rawFormatted);
    const parts = text.split(/\s+to\s+|\.\.|\s+-\s+/i).map((s) => s.trim()).filter(Boolean);
    if (parts.length !== 2) {
      throw Error(`${rowLabel}: invalid Date Range "${text}" (use YYYY-MM-DD to YYYY-MM-DD)`);
    }
    const startDate = parseIsoDate(null, parts[0], rowLabel);
    const endDate = parseIsoDate(null, parts[1], rowLabel);
    const startMs = Date.parse(`${startDate}T00:00:00Z`);
    const endMs = Date.parse(`${endDate}T00:00:00Z`);
    if (endMs < startMs) {
      throw Error(`${rowLabel}: Date Range end must be on or after start`);
    }
    const spanDays = Math.round((endMs - startMs) / MS_PER_DAY) + 1;
    if (spanDays > MAX_DATE_RANGE_DAYS) {
      throw Error(`${rowLabel}: Date Range exceeds ${MAX_DATE_RANGE_DAYS} days`);
    }
    return { dates: [], startDate, endDate, days: [] };
  }

  const text = asCellText(rawFormula, rawFormatted);
  const parts = text.split(',').map((s) => s.trim().toLowerCase().replace(/\s+/g, ' ')).filter(Boolean);
  if (!parts.length) {
    throw Error(`${rowLabel}: empty When for Days`);
  }
  const daySet = new Set();
  for (const part of parts) {
    const mapped = DAY_TOKENS[part];
    if (!mapped) {
      throw Error(`${rowLabel}: invalid day token "${part}"`);
    }
    for (const d of mapped) daySet.add(d);
  }
  return { dates: [], startDate: null, endDate: null, days: [...daySet].sort((a, b) => a - b) };
}

async function sha256Hex(text) {
  const bytes = new TextEncoder().encode(text);
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  return [...digest].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export function encodeMessages(values) {
  if (JSON.stringify(values?.[0]) !== JSON.stringify(['Occasion', 'Title', 'Message'])) {
    throw Error('Check Messages headers');
  }
  const rows = [];
  const groups = new Set();
  for (const [index, cells] of values.entries()) {
    if (!index || cells.every((v) => !String(v).trim())) continue;
    if (
      cells.length !== 3 ||
      cells.some(
        (v, i) =>
          typeof v !== 'string' ||
          !v.trim() ||
          v.trim().startsWith('=') ||
          v.trim().length > [160, 100, 300][i],
      )
    ) {
      throw Error('Check Messages row ' + (index + 1));
    }
    const row = cells.map((v) => v.trim());
    groups.add(row[0]);
    rows.push(row);
  }
  for (const key of MANDATORY_EVERGREEN_GROUPS) {
    if (!groups.has(key)) throw Error('Missing Messages group ' + key);
  }
  const body = JSON.stringify({ schema: 1, rows });
  if (body.length > MAX_PAYLOAD_BYTES) throw Error('Messages too large');
  return body;
}

export async function encodeScheduledRows(formulaValues, formattedValues) {
  if (formulaValues == null) return [];
  if (!Array.isArray(formulaValues) || formulaValues.length === 0) {
    throw Error('Check Scheduled headers');
  }
  const headerRow = formulaValues[0].map((v) => String(v ?? '').trim().toLowerCase());
  if (
    headerRow.length !== SCHEDULED_HEADERS.length ||
    SCHEDULED_HEADERS.some((h, i) => headerRow[i] !== h)
  ) {
    throw Error('Check Scheduled headers');
  }

  const formatted = Array.isArray(formattedValues) ? formattedValues : formulaValues;
  const scheduled = [];
  const usedIds = new Set();

  for (let index = 1; index < formulaValues.length; index++) {
    const fRow = Array.isArray(formulaValues[index]) ? formulaValues[index] : [];
    const vRow = Array.isArray(formatted[index]) ? formatted[index] : fRow;
    const rowLabel = `Scheduled row ${index + 1}`;

    // Formula guard applies to all rows, active or inactive.
    for (const cell of fRow) {
      if (isFormula(cell)) {
        throw Error(`Formula not allowed in ${rowLabel}`);
      }
    }

    const rowBlank = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].every(
      (col) => asCellText(fRow[col], vRow[col]) === '',
    );
    if (rowBlank) continue;

    const active = parseActive(asCellText(fRow[1], vRow[1]), rowLabel);
    if (!active) continue;

    const schedule = parseScheduleType(asCellText(fRow[2], vRow[2]), rowLabel);
    const when = parseWhen(schedule, fRow[3], vRow[3], rowLabel);
    const delivery = parseDelivery(asCellText(fRow[5], vRow[5]), rowLabel);
    const time = parseTime(fRow[4], vRow[4], delivery, rowLabel);

    const rawTitle = fRow[6];
    const title = typeof rawTitle === 'string' ? rawTitle.trim() : '';
    if (!title || title.length > 100) {
      throw Error(`${rowLabel}: Title must be 1 to 100 characters`);
    }

    const rawMessage = fRow[7];
    const message = typeof rawMessage === 'string' ? rawMessage.trim() : '';
    if (!message || message.length > 300) {
      throw Error(`${rowLabel}: Message must be 1 to 300 characters`);
    }

    const styleText = asCellText(fRow[8], vRow[8]).toLowerCase() || 'normal';
    if (!ALLOWED_STYLES.has(styleText)) {
      throw Error(`${rowLabel}: invalid Style "${styleText}" (use Normal, Important, or Celebration)`);
    }

    const actionText = asCellText(fRow[9], vRow[9]);
    let action = null;
    if (actionText !== '') {
      const normalizedAction = actionText.toLowerCase();
      if (!ALLOWED_ACTIONS.has(normalizedAction)) {
        throw Error(`${rowLabel}: invalid Action route "${actionText}"`);
      }
      action = normalizedAction;
    }

    const rawId = asCellText(fRow[0], vRow[0]).toLowerCase();
    let id;
    if (rawId !== '') {
      if (!ID_RE.test(rawId)) {
        throw Error(`${rowLabel}: invalid ID "${rawId}"`);
      }
      if (usedIds.has(rawId)) {
        throw Error(`Duplicate Scheduled ID "${rawId}"`);
      }
      id = rawId;
    } else {
      const whenKey = schedule === 'date'
        ? when.dates.join(',')
        : schedule === 'date_range'
          ? `${when.startDate}..${when.endDate}`
          : when.days.join(',');
      const base = `auto_${(await sha256Hex(`${schedule}|${whenKey}|${time ?? ''}|${delivery}|${title}`)).slice(0, 12)}`;
      id = base;
      let suffix = 2;
      while (usedIds.has(id)) {
        id = `${base}_${suffix++}`;
      }
    }
    usedIds.add(id);

    scheduled.push({
      id,
      schedule,
      dates: when.dates,
      startDate: when.startDate,
      endDate: when.endDate,
      days: when.days,
      time,
      delivery,
      title,
      message,
      style: styleText,
      action,
    });
  }

  return scheduled;
}

export async function encodeMessagesV2(
  evergreenFormulaValues,
  scheduledFormulaValues,
  scheduledFormattedValues,
) {
  const v1Body = encodeMessages(evergreenFormulaValues);
  const v1Parsed = JSON.parse(v1Body);
  const scheduled = await encodeScheduledRows(
    scheduledFormulaValues,
    scheduledFormattedValues,
  );
  const v2Body = JSON.stringify({
    schema: 2,
    evergreen: { rows: v1Parsed.rows },
    scheduled,
  });
  if (v2Body.length > MAX_PAYLOAD_BYTES) {
    throw Error('Messages v2 too large');
  }
  const contentHash = await sha256Hex(v2Body);
  return { v1Body, v2Body, contentHash };
}
