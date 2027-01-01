// Only literal text from Messages (A:C legacy or A:H organized), Message Rules A:H,
// and validated Scheduled A:J is public.
// Read formula values first so formulas cannot leak values from other tabs.

const MANDATORY_EVERGREEN_GROUPS = [
  'After class',
  'Thursday',
  'Friday',
  'Saturday',
  'Other holiday',
];

export const EVERGREEN_CATEGORIES = [
  'After class',
  'Thursday',
  'Friday',
  'Saturday',
  'Exam Thursday',
  'Exam Friday',
  'Exam Saturday',
  'Holidays',
];

export const DEFAULT_EVERGREEN_RULES = {
  'After class': {
    active: true,
    trigger: 'after_class',
    days: [1, 2, 3, 4, 7],
    time: null,
    delivery: 'home_card',
    style: 'normal',
    action: '/routine',
    holidayMode: null,
  },
  Thursday: {
    active: true,
    trigger: 'weekly',
    days: [4],
    time: '20:00',
    delivery: 'notification',
    style: 'normal',
    action: null,
    holidayMode: null,
  },
  Friday: {
    active: true,
    trigger: 'weekly',
    days: [5],
    time: '10:00',
    delivery: 'both',
    style: 'normal',
    action: null,
    holidayMode: null,
  },
  Saturday: {
    active: true,
    trigger: 'weekly',
    days: [6],
    time: '11:00',
    delivery: 'both',
    style: 'normal',
    action: null,
    holidayMode: null,
  },
  'Exam Thursday': {
    active: true,
    trigger: 'exam_weekly',
    days: [4],
    time: '20:00',
    delivery: 'notification',
    style: 'normal',
    action: '/exams',
    holidayMode: null,
  },
  'Exam Friday': {
    active: true,
    trigger: 'exam_weekly',
    days: [5],
    time: '10:00',
    delivery: 'both',
    style: 'normal',
    action: '/exams',
    holidayMode: null,
  },
  'Exam Saturday': {
    active: true,
    trigger: 'exam_weekly',
    days: [6],
    time: '11:00',
    delivery: 'both',
    style: 'normal',
    action: '/exams',
    holidayMode: null,
  },
  Holidays: {
    active: true,
    trigger: 'holiday',
    days: [],
    time: '10:00',
    delivery: 'notification',
    style: 'celebration',
    action: '/holidays',
    holidayMode: 'first_day',
  },
};

const EVERGREEN_CATEGORY_BY_LOWER = new Map(
  EVERGREEN_CATEGORIES.map((name) => [name.toLowerCase(), name]),
);

const ORGANIZED_MESSAGES_HEADERS = [
  'active',
  'category',
  'title',
  'message',
  'time',
  'delivery',
  'style',
  'open',
];

const MESSAGE_RULES_HEADERS = [
  'active',
  'category',
  'when',
  'time',
  'delivery',
  'style',
  'open',
];

const LEGACY_SCHEDULED_HEADERS = [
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

const EASY_SCHEDULED_HEADERS = [
  'active',
  'title',
  'message',
  'delivery',
  'start date',
  'end date',
  'days',
  'time',
  'style',
  'open',
  'department',
];

const ALL_DEPARTMENT_TOKENS = new Set([
  '',
  'all',
  'all departments',
  'all department',
  'all depts',
  'all dept',
  'everyone',
]);

const DEPARTMENT_TOKENS = {
  cse: 'cse',
  'computer science': 'cse',
  'computer science & engineering': 'cse',
  'computer science and engineering': 'cse',
  eee: 'eee',
  electrical: 'eee',
  'electrical & electronic engineering': 'eee',
  'electrical and electronic engineering': 'eee',
  ce: 'ce',
  civil: 'ce',
  'civil engineering': 'ce',
  me: 'me',
  mechanical: 'me',
  'mechanical engineering': 'me',
  ipe: 'ipe',
  industrial: 'ipe',
  'industrial & production engineering': 'ipe',
  'industrial and production engineering': 'ipe',
  te: 'te',
  txe: 'te',
  textile: 'te',
  'textile engineering': 'te',
  arch: 'arch',
  architecture: 'arch',
  'b.arch': 'arch',
  bba: 'bba',
  business: 'bba',
  'business administration': 'bba',
  sob: 'bba',
  mpe: 'mpe',
};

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

const FRIENDLY_ACTIONS = {
  none: null,
  home: '/home',
  routine: '/routine',
  'all routines': '/all-routines',
  'all-routines': '/all-routines',
  exam: '/exams',
  exams: '/exams',
  quiz: '/quizzes',
  quizzes: '/quizzes',
  result: '/results',
  results: '/results',
  cgpa: '/results',
  fee: '/payments',
  fees: '/payments',
  payment: '/payments',
  payments: '/payments',
  notice: '/notices',
  notices: '/notices',
  club: '/clubs',
  clubs: '/clubs',
  bus: '/bus',
  'bus schedule': '/bus',
  holiday: '/holidays',
  holidays: '/holidays',
  notification: '/notifications',
  notifications: '/notifications',
  setting: '/settings',
  settings: '/settings',
  more: '/more',
};

const ALLOWED_STYLES = new Set(['normal', 'important', 'celebration']);
const ID_RE = /^[a-z0-9_-]{2,48}$/;
const ISO_DATE_RE = /^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$/;
const TIME_24_RE = /^(\d{1,2}):(\d{2})$/;
const TIME_12_RE = /^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$/i;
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
  const preferred =
    formattedCell !== undefined && formattedCell !== null
      ? formattedCell
      : formulaCell;
  if (preferred === undefined || preferred === null) return '';
  return String(preferred).trim();
}

function hasCellValue(formulaCell, formattedCell) {
  return (
    typeof formulaCell === 'number' ||
    asCellText(formulaCell, formattedCell) !== ''
  );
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
    // Sheets stores time as a fractional day, even in date-only cells.
    // Use the calendar day here. The Time column controls delivery.
    return formatUtcDate(SHEETS_EPOCH_UTC + Math.floor(rawFormula) * MS_PER_DAY);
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

function parseActive(rawFormula, rawFormatted, rowLabel) {
  if (rawFormula === true) return true;
  if (rawFormula === false) return false;
  const text = asCellText(rawFormula, rawFormatted);
  const lower = text.toLowerCase();
  if (['yes', 'true', '1', 'on', 'checked'].includes(lower)) return true;
  if (['no', 'false', '0', 'off'].includes(lower)) return false;
  throw Error(`${rowLabel}: invalid Active "${text}" (use checkbox or Yes/No)`);
}

function parseScheduleType(text, rowLabel) {
  const lower = text.toLowerCase().replace(/\s+/g, ' ');
  if (['date', 'dates'].includes(lower)) return 'date';
  if (['date range', 'date_range', 'range'].includes(lower)) return 'date_range';
  if (['days', 'day', 'weekly'].includes(lower)) return 'days';
  throw Error(
    `${rowLabel}: invalid Schedule "${text}" (use Date, Date Range, or Days)`,
  );
}

function parseDelivery(text, rowLabel) {
  const lower = text.toLowerCase().replace(/\s+/g, ' ');
  if (
    ['notification', 'notification only', 'notification_only', 'notif'].includes(
      lower,
    )
  ) {
    return 'notification';
  }
  if (
    ['home card', 'home_card', 'card', 'card only', 'home'].includes(lower)
  ) {
    return 'home_card';
  }
  if (['both', 'notification and card'].includes(lower)) {
    return 'both';
  }
  throw Error(
    `${rowLabel}: invalid Delivery "${text}" (use Notification, Home Card, or Both)`,
  );
}

function parseTime(rawFormula, rawFormatted, delivery, rowLabel) {
  const text = asCellText(rawFormula, rawFormatted);
  const lower = text.toLowerCase().replace(/\s+/g, ' ');
  const isEmpty =
    (rawFormula === undefined || rawFormula === null || rawFormula === '') &&
    text === '';
  if (isEmpty || lower === 'all day' || lower === 'all-day' || lower === 'anytime') {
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
    const min = m12[2] === undefined ? 0 : Number(m12[2]);
    const meridiem = m12[3].toLowerCase();
    if (h >= 1 && h <= 12 && min >= 0 && min <= 59) {
      if (meridiem === 'am' && h === 12) h = 0;
      else if (meridiem === 'pm' && h !== 12) h += 12;
      return `${pad2(h)}:${pad2(min)}`;
    }
    throw Error(`${rowLabel}: invalid Time "${text}"`);
  }
  throw Error(`${rowLabel}: invalid Time "${text}" (use e.g. 9:00 AM or 20:30)`);
}

function parseDaysList(rawFormula, rawFormatted, rowLabel) {
  const text = asCellText(rawFormula, rawFormatted);
  const parts = text
    .split(',')
    .map((s) => s.trim().toLowerCase().replace(/\s+/g, ' '))
    .filter(Boolean);
  if (!parts.length) {
    throw Error(`${rowLabel}: empty Days`);
  }
  const daySet = new Set();
  for (const part of parts) {
    const mapped = DAY_TOKENS[part];
    if (!mapped) {
      throw Error(`${rowLabel}: invalid day token "${part}"`);
    }
    for (const d of mapped) daySet.add(d);
  }
  return {
    dates: [],
    startDate: null,
    endDate: null,
    days: [...daySet].sort((a, b) => a - b),
  };
}

function parseDateRangeValues(startDate, endDate, rowLabel) {
  const startMs = Date.parse(`${startDate}T00:00:00Z`);
  const endMs = Date.parse(`${endDate}T00:00:00Z`);
  if (endMs < startMs) {
    throw Error(`${rowLabel}: Date Range end must be on or after start`);
  }
  const spanDays = Math.round((endMs - startMs) / MS_PER_DAY) + 1;
  if (spanDays > MAX_DATE_RANGE_DAYS) {
    throw Error(`${rowLabel}: Date Range exceeds ${MAX_DATE_RANGE_DAYS} days`);
  }
  if (startDate === endDate) {
    return {
      schedule: 'date',
      dates: [startDate],
      startDate: null,
      endDate: null,
      days: [],
    };
  }
  return {
    schedule: 'date_range',
    dates: [],
    startDate,
    endDate,
    days: [],
  };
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
    const parts = text
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
    if (!parts.length) {
      throw Error(`${rowLabel}: empty When for Date`);
    }
    const dates = [...new Set(parts.map((p) => parseIsoDate(null, p, rowLabel)))].sort();
    return { dates, startDate: null, endDate: null, days: [] };
  }

  if (schedule === 'date_range') {
    const text = asCellText(rawFormula, rawFormatted);
    const parts = text
      .split(/\s+to\s+|\.\.|\s+-\s+/i)
      .map((s) => s.trim())
      .filter(Boolean);
    if (parts.length !== 2) {
      throw Error(
        `${rowLabel}: invalid Date Range "${text}" (use YYYY-MM-DD to YYYY-MM-DD)`,
      );
    }
    const startDate = parseIsoDate(null, parts[0], rowLabel);
    const endDate = parseIsoDate(null, parts[1], rowLabel);
    const ranged = parseDateRangeValues(startDate, endDate, rowLabel);
    return {
      dates: ranged.dates,
      startDate: ranged.startDate,
      endDate: ranged.endDate,
      days: [],
    };
  }

  return parseDaysList(rawFormula, rawFormatted, rowLabel);
}

function parseAction(rawFormula, rawFormatted, rowLabel) {
  const actionText = asCellText(rawFormula, rawFormatted);
  if (actionText === '') return null;
  const normalized = actionText.toLowerCase().replace(/\s+/g, ' ');
  if (Object.hasOwn(FRIENDLY_ACTIONS, normalized)) {
    return FRIENDLY_ACTIONS[normalized];
  }
  if (ALLOWED_ACTIONS.has(normalized)) {
    return normalized;
  }
  throw Error(`${rowLabel}: invalid Open/Action "${actionText}"`);
}

function parseDepartments(rawFormula, rawFormatted, rowLabel) {
  const text = asCellText(rawFormula, rawFormatted);
  if (text === '') return [];
  const parts = text
    .split(',')
    .map((s) => s.trim().toLowerCase().replace(/\s+/g, ' '))
    .filter(Boolean);
  if (!parts.length) return [];
  const hasAll = parts.some((p) => ALL_DEPARTMENT_TOKENS.has(p));
  const specific = parts.filter((p) => !ALL_DEPARTMENT_TOKENS.has(p));
  if (hasAll) {
    if (specific.length > 0) {
      throw Error(
        `${rowLabel}: choose either All or specific department(s), not both`,
      );
    }
    return [];
  }
  const set = new Set();
  for (const part of specific) {
    const mapped = DEPARTMENT_TOKENS[part];
    if (!mapped) {
      throw Error(
        `${rowLabel}: invalid Department "${part}" (use All, CSE, EEE, CE, ME, IPE, TE, ARCH, or BBA)`,
      );
    }
    set.add(mapped);
  }
  return [...set].sort();
}

function detectScheduledLayout(headerRow) {
  const matchesEasyBase =
    headerRow.length >= 10 &&
    EASY_SCHEDULED_HEADERS.slice(0, 10).every((expected, i) => {
      const actual = headerRow[i];
      if (i === 4) return actual === expected || actual === 'date';
      if (i === 9) return actual === expected || actual === 'action';
      return actual === expected;
    });
  if (matchesEasyBase && headerRow.length === 10) return 'easy';
  if (
    matchesEasyBase &&
    headerRow.length === 11 &&
    (headerRow[10] === 'department' || headerRow[10] === 'departments')
  ) {
    return 'easy';
  }

  if (headerRow.length !== 10) return null;
  const isLegacy = LEGACY_SCHEDULED_HEADERS.every(
    (expected, i) => headerRow[i] === expected,
  );
  if (isLegacy) return 'legacy';
  return null;
}

async function sha256Hex(text) {
  const bytes = new TextEncoder().encode(text);
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  return [...digest].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function assignAutoId(seedKey, usedIds) {
  const base = `auto_${(await sha256Hex(seedKey)).slice(0, 12)}`;
  let id = base;
  let suffix = 2;
  while (usedIds.has(id)) {
    id = `${base}_${suffix++}`;
  }
  usedIds.add(id);
  return id;
}

function buildWhenKey(schedule, when) {
  if (schedule === 'date') return when.dates.join(',');
  if (schedule === 'date_range') return `${when.startDate}..${when.endDate}`;
  return when.days.join(',');
}

export function encodeMessages(values) {
  if (
    JSON.stringify(values?.[0]) !==
    JSON.stringify(['Occasion', 'Title', 'Message'])
  ) {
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
  const headerRow = formulaValues[0].map((v) =>
    String(v ?? '').trim().toLowerCase().replace(/\s+/g, ' '),
  );
  const layout = detectScheduledLayout(headerRow);
  if (!layout) {
    throw Error('Check Scheduled headers');
  }

  const formatted = Array.isArray(formattedValues)
    ? formattedValues
    : formulaValues;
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

    if (layout === 'easy') {
      // Treat a row containing only an unchecked checkbox (FALSE) as blank.
      const restBlank = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].every(
        (col) => !hasCellValue(fRow[col], vRow[col]),
      );
      if (restBlank && !hasCellValue(fRow[0], vRow[0])) continue;
      if (restBlank && (fRow[0] === false || asCellText(fRow[0], vRow[0]).toLowerCase() === 'false')) {
        continue;
      }

      const active = parseActive(fRow[0], vRow[0], rowLabel);
      if (!active) continue;

      const rawTitle = fRow[1];
      const title = typeof rawTitle === 'string' ? rawTitle.trim() : '';
      if (!title || title.length > 100) {
        throw Error(`${rowLabel}: Title must be 1 to 100 characters`);
      }

      const rawMessage = fRow[2];
      const message = typeof rawMessage === 'string' ? rawMessage.trim() : '';
      if (!message || message.length > 300) {
        throw Error(`${rowLabel}: Message must be 1 to 300 characters`);
      }

      const delivery = parseDelivery(asCellText(fRow[3], vRow[3]), rowLabel);
      const hasStart = hasCellValue(fRow[4], vRow[4]);
      const hasEnd = hasCellValue(fRow[5], vRow[5]);
      const hasDays = hasCellValue(fRow[6], vRow[6]);

      if ((hasStart || hasEnd) && hasDays) {
        throw Error(`${rowLabel}: choose either Date(s) or Days, not both`);
      }
      if (hasEnd && !hasStart) {
        throw Error(`${rowLabel}: End Date requires a Start Date`);
      }
      if (!hasStart && !hasDays) {
        throw Error(`${rowLabel}: set a Start Date or pick Days`);
      }

      let schedule;
      let when;
      if (hasDays) {
        schedule = 'days';
        when = parseDaysList(fRow[6], vRow[6], rowLabel);
      } else if (hasEnd) {
        const startDate = parseIsoDate(fRow[4], vRow[4], rowLabel);
        const endDate = parseIsoDate(fRow[5], vRow[5], rowLabel);
        const ranged = parseDateRangeValues(startDate, endDate, rowLabel);
        schedule = ranged.schedule;
        when = {
          dates: ranged.dates,
          startDate: ranged.startDate,
          endDate: ranged.endDate,
          days: [],
        };
      } else {
        schedule = 'date';
        when = parseWhen('date', fRow[4], vRow[4], rowLabel);
      }

      const time = parseTime(fRow[7], vRow[7], delivery, rowLabel);
      const styleText = asCellText(fRow[8], vRow[8]).toLowerCase() || 'normal';
      if (!ALLOWED_STYLES.has(styleText)) {
        throw Error(
          `${rowLabel}: invalid Style "${styleText}" (use Normal, Important, or Celebration)`,
        );
      }
      const action = parseAction(fRow[9], vRow[9], rowLabel);
      const departments = parseDepartments(fRow[10], vRow[10], rowLabel);

      // Stable auto-ID omits title/message so fixing typos updates the same alarm.
      const seedKey =
        departments.length > 0
          ? `${schedule}|${buildWhenKey(schedule, when)}|${time ?? ''}|${delivery}|${departments.join(',')}`
          : `${schedule}|${buildWhenKey(schedule, when)}|${time ?? ''}|${delivery}`;
      const id = await assignAutoId(seedKey, usedIds);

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
        ...(departments.length > 0 ? { departments } : {}),
      });
      continue;
    }

    // Legacy v2 layout: ID | Active | Schedule | When | Time | Delivery | Title | Message | Style | Action
    const rowBlank = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].every(
      (col) => !hasCellValue(fRow[col], vRow[col]),
    );
    if (rowBlank) continue;

    const active = parseActive(fRow[1], vRow[1], rowLabel);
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
      throw Error(
        `${rowLabel}: invalid Style "${styleText}" (use Normal, Important, or Celebration)`,
      );
    }

    const action = parseAction(fRow[9], vRow[9], rowLabel);

    const rawId = asCellText(fRow[0], vRow[0]).toLowerCase();
    let id;
    if (rawId !== '') {
      if (!ID_RE.test(rawId)) {
        throw Error(`${rowLabel}: invalid ID "${rawId}"`);
      }
      if (usedIds.has(rawId)) {
        throw Error(`Duplicate Scheduled ID "${rawId}"`);
      }
      usedIds.add(rawId);
      id = rawId;
    } else {
      id = await assignAutoId(
        `${schedule}|${buildWhenKey(schedule, when)}|${time ?? ''}|${delivery}|${title}`,
        usedIds,
      );
    }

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

function cloneDefaultEvergreenRules() {
  return Object.fromEntries(
    EVERGREEN_CATEGORIES.map((name) => [
      name,
      {
        ...DEFAULT_EVERGREEN_RULES[name],
        days: [...DEFAULT_EVERGREEN_RULES[name].days],
      },
    ]),
  );
}

function detectMessagesLayout(headerRow) {
  if (
    headerRow.length === 3 &&
    headerRow[0] === 'occasion' &&
    headerRow[1] === 'title' &&
    headerRow[2] === 'message'
  ) {
    return 'legacy';
  }
  if (
    headerRow.length === 8 &&
    ORGANIZED_MESSAGES_HEADERS.every((expected, i) => {
      const actual = headerRow[i];
      if (i === 1) return actual === 'category' || actual === 'occasion';
      if (i === 7) return actual === 'open' || actual === 'action';
      return actual === expected;
    })
  ) {
    return 'organized';
  }
  return null;
}

function parseRuleTime(rawFormula, rawFormatted, delivery, rowLabel) {
  const text = asCellText(rawFormula, rawFormatted);
  const lower = text.toLowerCase().replace(/\s+/g, ' ');
  const isEmpty =
    (rawFormula === undefined || rawFormula === null || rawFormula === '') &&
    text === '';
  if (
    isEmpty ||
    lower === 'all day' ||
    lower === 'all-day' ||
    lower === 'anytime' ||
    lower === 'after class' ||
    lower === 'after last class'
  ) {
    return null;
  }
  return parseTime(rawFormula, rawFormatted, delivery, rowLabel);
}

export function encodeEvergreenRules(formulaValues, formattedValues = null) {
  if (formulaValues == null) return null;
  if (!Array.isArray(formulaValues) || formulaValues.length === 0) {
    throw Error('Check Message Rules headers');
  }
  const headerRow = formulaValues[0].map((v) =>
    String(v ?? '').trim().toLowerCase().replace(/\s+/g, ' '),
  );
  const headerValid =
    (headerRow.length === 7 || (headerRow.length === 8 && headerRow[7] === 'notes')) &&
    MESSAGE_RULES_HEADERS.every((expected, i) => {
      const actual = headerRow[i];
      if (i === 6) return actual === 'open' || actual === 'action';
      return actual === expected;
    });
  if (!headerValid) {
    throw Error('Check Message Rules headers');
  }

  const formatted = Array.isArray(formattedValues)
    ? formattedValues
    : formulaValues;
  const rules = cloneDefaultEvergreenRules();
  const seenCategories = new Set();

  for (let index = 1; index < formulaValues.length; index++) {
    const fRow = Array.isArray(formulaValues[index]) ? formulaValues[index] : [];
    const vRow = Array.isArray(formatted[index]) ? formatted[index] : fRow;
    const rowLabel = `Message Rules row ${index + 1}`;

    for (const cell of fRow) {
      if (isFormula(cell)) {
        throw Error(`Formula not allowed in ${rowLabel}`);
      }
    }

    const rowBlank = [0, 1, 2, 3, 4, 5, 6, 7].every(
      (col) => !hasCellValue(fRow[col], vRow[col]),
    );
    if (rowBlank) continue;

    const restBlank = [1, 2, 3, 4, 5, 6, 7].every(
      (col) => !hasCellValue(fRow[col], vRow[col]),
    );
    if (
      restBlank &&
      (fRow[0] === false || asCellText(fRow[0], vRow[0]).toLowerCase() === 'false')
    ) {
      continue;
    }

    const active = parseActive(fRow[0], vRow[0], rowLabel);
    const categoryText = asCellText(fRow[1], vRow[1]);
    const category = EVERGREEN_CATEGORY_BY_LOWER.get(
      categoryText.toLowerCase().replace(/\s+/g, ' '),
    );
    if (!category) {
      throw Error(`${rowLabel}: invalid Category "${categoryText}"`);
    }
    if (seenCategories.has(category)) {
      throw Error(`Duplicate Message Rules category "${category}"`);
    }
    seenCategories.add(category);

    const baseRule = DEFAULT_EVERGREEN_RULES[category];
    const whenText = asCellText(fRow[2], vRow[2]);
    const whenLower = whenText.toLowerCase().replace(/\s+/g, ' ');
    let trigger = baseRule.trigger;
    let days = [...baseRule.days];
    let holidayMode = baseRule.holidayMode;

    if (category === 'After class') {
      trigger = 'after_class';
      holidayMode = null;
      if (
        whenLower === '' ||
        whenLower === 'after class' ||
        whenLower === 'after last class' ||
        whenLower === 'class days'
      ) {
        days = [1, 2, 3, 4, 7];
      } else {
        days = parseDaysList(fRow[2], vRow[2], rowLabel).days;
      }
    } else if (category === 'Holidays') {
      trigger = 'holiday';
      days = [];
      if (
        whenLower === '' ||
        whenLower === 'first day' ||
        whenLower === 'first day only' ||
        whenLower === 'holiday start' ||
        whenLower === 'start'
      ) {
        holidayMode = 'first_day';
      } else if (
        whenLower === 'all days' ||
        whenLower === 'all holiday days' ||
        whenLower === 'every day' ||
        whenLower === 'everyday' ||
        whenLower === 'daily'
      ) {
        holidayMode = 'all_days';
      } else {
        throw Error(
          `${rowLabel}: invalid holiday When "${whenText}" (use First day or All days)`,
        );
      }
    } else if (category.startsWith('Exam ')) {
      trigger = 'exam_weekly';
      holidayMode = null;
      const stripped = whenText.replace(/^exam\s+/i, '').trim();
      days = parseDaysList(null, stripped, rowLabel).days;
    } else {
      trigger = 'weekly';
      holidayMode = null;
      days = parseDaysList(fRow[2], vRow[2], rowLabel).days;
    }

    const delivery = parseDelivery(asCellText(fRow[4], vRow[4]), rowLabel);
    const time = parseRuleTime(fRow[3], vRow[3], delivery, rowLabel);
    const styleText = asCellText(fRow[5], vRow[5]).toLowerCase() || 'normal';
    if (!ALLOWED_STYLES.has(styleText)) {
      throw Error(
        `${rowLabel}: invalid Style "${styleText}" (use Normal, Important, or Celebration)`,
      );
    }
    const action = parseAction(fRow[6], vRow[6], rowLabel);

    rules[category] = {
      active,
      trigger,
      days,
      time,
      delivery,
      style: styleText,
      action,
      holidayMode,
    };
  }

  return rules;
}

function encodeEvergreenMessages(formulaValues, formattedValues = null) {
  if (!Array.isArray(formulaValues) || formulaValues.length === 0) {
    throw Error('Check Messages headers');
  }
  const headerRow = formulaValues[0].map((v) =>
    String(v ?? '').trim().toLowerCase().replace(/\s+/g, ' '),
  );
  const layout = detectMessagesLayout(headerRow);
  if (!layout) {
    throw Error('Check Messages headers');
  }

  if (layout === 'legacy') {
    const v1Parsed = JSON.parse(encodeMessages(formulaValues));
    return {
      rows: v1Parsed.rows,
      overrides: {},
      pausedMandatoryGroups: new Set(),
      allHolidaysPaused: false,
      layout: 'legacy',
    };
  }

  const formatted = Array.isArray(formattedValues)
    ? formattedValues
    : formulaValues;
  const rows = [];
  const groups = new Set();
  const overrides = {};
  const pausedByGroup = new Map();
  let activeHolidayRows = 0;
  let pausedHolidayRows = 0;

  for (let index = 1; index < formulaValues.length; index++) {
    const fRow = Array.isArray(formulaValues[index]) ? formulaValues[index] : [];
    const vRow = Array.isArray(formatted[index]) ? formatted[index] : fRow;
    const rowLabel = `Messages row ${index + 1}`;

    // Formula guard applies to every cell of every row (banners, spacers, paused).
    for (const cell of fRow) {
      if (isFormula(cell)) {
        throw Error(`Formula not allowed in ${rowLabel}`);
      }
    }

    const restBlank = [1, 2, 3, 4, 5, 6, 7].every(
      (col) => !hasCellValue(fRow[col], vRow[col]),
    );
    if (restBlank) {
      // Blank spacer rows, blank ready-to-add rows, and visual section banners.
      continue;
    }

    const active = parseActive(fRow[0], vRow[0], rowLabel);
    const rawCat = fRow[1];
    const rawTitle = fRow[2];
    const rawMsg = fRow[3];
    if (
      typeof rawCat !== 'string' ||
      typeof rawTitle !== 'string' ||
      typeof rawMsg !== 'string'
    ) {
      throw Error(`Check Messages row ${index + 1}`);
    }
    const category = rawCat.trim();
    const title = rawTitle.trim();
    const message = rawMsg.trim();
    if (
      !category ||
      category.length > 160 ||
      !title ||
      title.length > 100 ||
      !message ||
      message.length > 300
    ) {
      throw Error(`Check Messages row ${index + 1}`);
    }

    const overrideObj = {};
    if (hasCellValue(fRow[5], vRow[5])) {
      overrideObj.delivery = parseDelivery(asCellText(fRow[5], vRow[5]), rowLabel);
    }
    if (hasCellValue(fRow[4], vRow[4])) {
      const timeText = asCellText(fRow[4], vRow[4]);
      const timeLower = timeText.toLowerCase().replace(/\s+/g, ' ');
      if (
        timeLower === 'all day' ||
        timeLower === 'all-day' ||
        timeLower === 'anytime' ||
        timeLower === 'after class' ||
        timeLower === 'after last class'
      ) {
        overrideObj.time = null;
      } else {
        overrideObj.time = parseTime(
          fRow[4],
          vRow[4],
          overrideObj.delivery ?? 'both',
          rowLabel,
        );
      }
    }
    if (hasCellValue(fRow[6], vRow[6])) {
      const styleText = asCellText(fRow[6], vRow[6]).toLowerCase();
      if (!ALLOWED_STYLES.has(styleText)) {
        throw Error(
          `${rowLabel}: invalid Style "${styleText}" (use Normal, Important, or Celebration)`,
        );
      }
      overrideObj.style = styleText;
    }
    if (hasCellValue(fRow[7], vRow[7])) {
      overrideObj.action = parseAction(fRow[7], vRow[7], rowLabel);
    }

    const isHolidayGroup =
      !['After class', 'Thursday', 'Friday', 'Saturday', 'Exam Thursday', 'Exam Friday', 'Exam Saturday'].includes(category);

    if (!active) {
      if (isHolidayGroup) pausedHolidayRows += 1;
      if (!pausedByGroup.has(category)) pausedByGroup.set(category, []);
      pausedByGroup.get(category).push([category, title, message]);
      continue;
    }

    if (isHolidayGroup) activeHolidayRows += 1;
    const rowIndex = rows.length;
    groups.add(category);
    rows.push([category, title, message]);
    if (Object.keys(overrideObj).length > 0) {
      overrides[String(rowIndex)] = overrideObj;
    }
  }

  const pausedMandatoryGroups = new Set();
  for (const key of MANDATORY_EVERGREEN_GROUPS) {
    if (!groups.has(key)) {
      const fallback = pausedByGroup.get(key);
      if (fallback?.length) {
        // Keep one paused row strictly for v1/old-v2 schema safety; v2 rules disable it.
        groups.add(key);
        rows.push(fallback[0]);
        if (key !== 'Other holiday') {
          pausedMandatoryGroups.add(key);
        }
      } else {
        throw Error('Missing Messages group ' + key);
      }
    }
  }

  const allHolidaysPaused = activeHolidayRows === 0 && pausedHolidayRows > 0;
  return {
    rows,
    overrides,
    pausedMandatoryGroups,
    allHolidaysPaused,
    layout: 'organized',
  };
}

export async function encodeMessagesV2(
  evergreenFormulaValues,
  scheduledFormulaValues,
  scheduledFormattedValues,
  evergreenFormattedValues = null,
  rulesFormulaValues = null,
  rulesFormattedValues = null,
) {
  const evergreen = encodeEvergreenMessages(
    evergreenFormulaValues,
    evergreenFormattedValues,
  );
  const v1Body = JSON.stringify({ schema: 1, rows: evergreen.rows });
  if (v1Body.length > MAX_PAYLOAD_BYTES) {
    throw Error('Messages too large');
  }
  const allScheduled = await encodeScheduledRows(
    scheduledFormulaValues,
    scheduledFormattedValues,
  );
  const scheduled = allScheduled.filter((item) => !item.departments?.length);
  const targetedScheduled = allScheduled.filter(
    (item) => item.departments?.length > 0,
  );

  let rules = encodeEvergreenRules(rulesFormulaValues, rulesFormattedValues);
  if (
    rules === null &&
    (evergreen.pausedMandatoryGroups.size > 0 || evergreen.allHolidaysPaused)
  ) {
    rules = cloneDefaultEvergreenRules();
  }
  if (rules !== null) {
    for (const key of evergreen.pausedMandatoryGroups) {
      if (Object.hasOwn(rules, key)) {
        rules[key] = { ...rules[key], active: false };
      }
    }
    if (evergreen.allHolidaysPaused && Object.hasOwn(rules, 'Holidays')) {
      rules.Holidays = { ...rules.Holidays, active: false };
    }
  }

  const hasOverrides = Object.keys(evergreen.overrides).length > 0;
  const v2Body = JSON.stringify({
    schema: 2,
    evergreen: {
      rows: evergreen.rows,
      ...(rules !== null ? { rules } : {}),
      ...(hasOverrides ? { overrides: evergreen.overrides } : {}),
    },
    scheduled,
    ...(targetedScheduled.length > 0 ? { targetedScheduled } : {}),
  });
  if (v2Body.length > MAX_PAYLOAD_BYTES) {
    throw Error('Messages v2 too large');
  }
  const contentHash = await sha256Hex(v2Body);
  return { v1Body, v2Body, contentHash };
}
