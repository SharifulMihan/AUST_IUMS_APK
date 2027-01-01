import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';
import { encodeMessagesV2 } from '../cloud/messages.mjs';

const GS_PATH = new URL('./setup_scheduled_sheet.gs', import.meta.url);
const GS_SOURCE = fs.readFileSync(GS_PATH, 'utf8');

const EVERGREEN_ROWS = [
  ['Occasion', 'Title', 'Message'],
  ...['After class', 'Thursday', 'Friday', 'Saturday', 'Other holiday'].map((k) => [
    k,
    'Title',
    'Text',
  ]),
];

const EASY_HEADERS = [
  'Active',
  'Title',
  'Message',
  'Delivery',
  'Start Date',
  'End Date',
  'Days',
  'Time',
  'Style',
  'Open',
];

const DataValidationCriteria = {
  VALUE_IN_LIST: 'VALUE_IN_LIST',
  CUSTOM_FORMULA: 'CUSTOM_FORMULA',
  DATE_IS_VALID_DATE: 'DATE_IS_VALID_DATE',
  CHECKBOX: 'CHECKBOX',
};

function colLettersToIndex(letters) {
  let idx = 0;
  for (const ch of letters.toUpperCase()) {
    idx = idx * 26 + (ch.charCodeAt(0) - 64);
  }
  return idx;
}

function parseA1(a1) {
  const m = /^([A-Z]+)(\d+)(?::([A-Z]+)(\d+))?$/i.exec(String(a1).trim());
  assert.ok(m, `Unsupported A1 range: ${a1}`);
  const c1 = colLettersToIndex(m[1]);
  const r1 = Number(m[2]);
  const c2 = m[3] ? colLettersToIndex(m[3]) : c1;
  const r2 = m[4] ? Number(m[4]) : r1;
  return { row: r1, col: c1, numRows: r2 - r1 + 1, numCols: c2 - c1 + 1 };
}

function translateRelativeFormula(formula, rowOffset) {
  if (!formula || rowOffset === 0) return formula;
  return formula.replace(/\b([A-Z]+)(\d+)\b/g, (match, col, rowStr) => {
    const nextRow = Number(rowStr) + rowOffset;
    return `${col}${nextRow}`;
  });
}

function createMockRule({ type, values, allowInvalid = true, helpText = '' }) {
  return {
    getCriteriaType: () => type,
    getCriteriaValues: () => values.slice(),
    getAllowInvalid: () => allowInvalid,
    getHelpText: () => helpText,
  };
}

function createDataValidationBuilder() {
  let type = null;
  let values = [];
  let allowInvalid = true;
  let helpText = '';
  const builder = {
    requireCheckbox() {
      type = DataValidationCriteria.CHECKBOX;
      values = [];
      return builder;
    },
    requireDate() {
      type = DataValidationCriteria.DATE_IS_VALID_DATE;
      values = [];
      return builder;
    },
    requireValueInList(list, showDropdown) {
      type = DataValidationCriteria.VALUE_IN_LIST;
      values = [list.slice(), Boolean(showDropdown)];
      return builder;
    },
    requireFormulaSatisfied(formula) {
      type = DataValidationCriteria.CUSTOM_FORMULA;
      values = [formula];
      return builder;
    },
    setAllowInvalid(flag) {
      allowInvalid = Boolean(flag);
      return builder;
    },
    setHelpText(text) {
      helpText = String(text);
      return builder;
    },
    build() {
      return createMockRule({ type, values, allowInvalid, helpText });
    },
  };
  return builder;
}

function createMockSheet(name, { maxRows = 250, maxCols = 10 } = {}) {
  const cells = new Map();
  const clearContentCalls = [];
  const clearValidationCalls = [];

  function key(r, c) {
    return `${r},${c}`;
  }

  function ensureCell(r, c) {
    const k = key(r, c);
    let cell = cells.get(k);
    if (!cell) {
      cell = { value: '', display: undefined, format: 'General', validation: null, isCheckbox: false };
      cells.set(k, cell);
    }
    return cell;
  }

  function formatDisplay(cell) {
    if (cell.display !== undefined) return cell.display;
    const v = cell.value;
    if (v === '' || v === null || v === undefined) return '';
    if (v === true) return 'TRUE';
    if (v === false) return 'FALSE';
    if (v instanceof Date) {
      const y = v.getFullYear();
      const m = String(v.getMonth() + 1).padStart(2, '0');
      const d = String(v.getDate()).padStart(2, '0');
      return `${y}-${m}-${d}`;
    }
    return String(v);
  }

  function makeRange(startRow, startCol, numRows, numCols) {
    return {
      getValues() {
        const out = [];
        for (let r = 0; r < numRows; r++) {
          const row = [];
          for (let c = 0; c < numCols; c++) {
            const cell = cells.get(key(startRow + r, startCol + c));
            row.push(cell ? cell.value : '');
          }
          out.push(row);
        }
        return out;
      },
      getDisplayValues() {
        const out = [];
        for (let r = 0; r < numRows; r++) {
          const row = [];
          for (let c = 0; c < numCols; c++) {
            const cell = cells.get(key(startRow + r, startCol + c));
            row.push(cell ? formatDisplay(cell) : '');
          }
          out.push(row);
        }
        return out;
      },
      getDisplayValue() {
        return this.getDisplayValues()[0][0];
      },
      setValues(matrix) {
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            const cell = ensureCell(startRow + r, startCol + c);
            cell.value = matrix[r][c];
            cell.display = undefined;
          }
        }
        return this;
      },
      setValue(val) {
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            const cell = ensureCell(startRow + r, startCol + c);
            cell.value = val;
            cell.display = undefined;
          }
        }
        return this;
      },
      setNumberFormat(fmt) {
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            ensureCell(startRow + r, startCol + c).format = fmt;
          }
        }
        return this;
      },
      setDataValidation(rule) {
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            const cell = ensureCell(startRow + r, startCol + c);
            if (rule && rule.getCriteriaType() === DataValidationCriteria.CUSTOM_FORMULA) {
              const baseFormula = rule.getCriteriaValues()[0];
              cell.validation = createMockRule({
                type: rule.getCriteriaType(),
                values: [translateRelativeFormula(baseFormula, r)],
                allowInvalid: rule.getAllowInvalid(),
                helpText: rule.getHelpText(),
              });
            } else {
              cell.validation = rule;
            }
          }
        }
        return this;
      },
      getDataValidation() {
        const cell = cells.get(key(startRow, startCol));
        return cell ? cell.validation : null;
      },
      clearDataValidations() {
        clearValidationCalls.push({ startRow, startCol, numRows, numCols });
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            const cell = cells.get(key(startRow + r, startCol + c));
            if (cell) cell.validation = null;
          }
        }
        return this;
      },
      clearContent() {
        clearContentCalls.push({ startRow, startCol, numRows, numCols });
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            const cell = cells.get(key(startRow + r, startCol + c));
            if (cell) {
              cell.value = '';
              cell.display = undefined;
            }
          }
        }
        return this;
      },
      insertCheckboxes() {
        const checkboxRule = createDataValidationBuilder().requireCheckbox().build();
        for (let r = 0; r < numRows; r++) {
          for (let c = 0; c < numCols; c++) {
            const cell = ensureCell(startRow + r, startCol + c);
            cell.isCheckbox = true;
            cell.validation = checkboxRule;
            // Match Google Sheets behavior: insertCheckboxes resets values to false.
            cell.value = false;
            cell.display = undefined;
          }
        }
        return this;
      },
      setBackground() { return this; },
      setBackgrounds() { return this; },
      setFontColor() { return this; },
      setFontColors() { return this; },
      setFontWeight() { return this; },
      setFontWeights() { return this; },
      setFontSize() { return this; },
      setFontSizes() { return this; },
      setHorizontalAlignment() { return this; },
      setHorizontalAlignments() { return this; },
      setVerticalAlignment() { return this; },
      setWrap() { return this; },
      setBorder() { return this; },
      setNote() { return this; },
      merge() { return this; },
      breakApart() { return this; },
    };
  }

  return {
    getName: () => name,
    getMaxRows: () => maxRows,
    getMaxColumns: () => maxCols,
    getLastColumn: () => {
      let last = 0;
      for (const [k, cell] of cells.entries()) {
        if (cell.value !== '' && cell.value !== null && cell.value !== undefined) {
          const col = Number(k.split(',')[1]);
          if (col > last) last = col;
        }
      }
      return last;
    },
    getLastRow() {
      let last = 0;
      for (const [k, cell] of cells.entries()) {
        if (cell.value !== '' && cell.value !== null && cell.value !== undefined) {
          const row = Number(k.split(',')[0]);
          if (row > last) last = row;
        }
      }
      return last;
    },
    getRange(a, b, c, d) {
      if (typeof a === 'string') {
        const p = parseA1(a);
        return makeRange(p.row, p.col, p.numRows, p.numCols);
      }
      return makeRange(a, b, c ?? 1, d ?? 1);
    },
    insertRowAfter(afterRow) {
      if (afterRow >= maxRows) maxRows += 1;
    },
    insertRowsAfter(afterRow, howMany) {
      maxRows += howMany;
    },
    insertColumnsAfter(afterCol, howMany) {
      maxCols += howMany;
    },
    insertRowBefore(beforeRow) {
      const next = new Map();
      for (const [k, cell] of cells.entries()) {
        const [r, c] = k.split(',').map(Number);
        next.set(key(r >= beforeRow ? r + 1 : r, c), cell);
      }
      cells.clear();
      for (const [k, v] of next.entries()) cells.set(k, v);
      maxRows += 1;
    },
    deleteRow(targetRow) {
      const next = new Map();
      for (const [k, cell] of cells.entries()) {
        const [r, c] = k.split(',').map(Number);
        if (r === targetRow) continue;
        next.set(key(r > targetRow ? r - 1 : r, c), cell);
      }
      cells.clear();
      for (const [k, v] of next.entries()) cells.set(k, v);
      maxRows = Math.max(1, maxRows - 1);
    },
    getFilter: () => null,
    setRowHeight() {},
    setFrozenRows() {},
    setColumnWidth() {},
    setTabColor() {},
    setHiddenGridlines() {},
    getIndex: () => 1,
    _cells: cells,
    _ensureCell: ensureCell,
    _clearContentCalls: clearContentCalls,
    _clearValidationCalls: clearValidationCalls,
    _setRawCell(row, col, value, { display, format, validation } = {}) {
      const cell = ensureCell(row, col);
      cell.value = value;
      cell.display = display;
      if (format !== undefined) cell.format = format;
      if (validation !== undefined) cell.validation = validation;
    },
    _getCell(row, col) {
      return cells.get(key(row, col));
    },
  };
}

function loadAppsScript(initialSheet = null) {
  const sheets = new Map();
  if (initialSheet) sheets.set(initialSheet.getName(), initialSheet);
  const alerts = [];
  const toasts = [];
  const logs = [];

  const ui = {
    ButtonSet: { OK: 'OK' },
    alert(title, body) {
      alerts.push({ title, body });
      return 'OK';
    },
    createMenu() {
      const menu = {
        addItem() { return menu; },
        addSeparator() { return menu; },
        addToUi() {},
      };
      return menu;
    },
  };

  const ss = {
    getSheetByName: (name) => sheets.get(name) || null,
    insertSheet(name) {
      const s = createMockSheet(name);
      sheets.set(name, s);
      return s;
    },
    getSpreadsheetTimeZone: () => 'Asia/Dhaka',
    toast(msg, title) {
      toasts.push({ msg, title });
    },
  };

  const context = {
    console,
    Logger: { log: (msg) => logs.push(String(msg)) },
    Date,
    Math,
    Number,
    String,
    Boolean,
    Array,
    Object,
    RegExp,
    Error,
    isFinite,
    isNaN,
    SpreadsheetApp: {
      DataValidationCriteria,
      getActiveSpreadsheet: () => ss,
      getUi: () => ui,
      newDataValidation: createDataValidationBuilder,
    },
    Session: { getScriptTimeZone: () => 'Asia/Dhaka' },
    Utilities: {
      formatDate(date, tz) {
        if (tz === 'Asia/Dhaka') {
          const shifted = new Date(date.getTime() + 6 * 3600000);
          const y = shifted.getUTCFullYear();
          const m = String(shifted.getUTCMonth() + 1).padStart(2, '0');
          const d = String(shifted.getUTCDate()).padStart(2, '0');
          return `${y}-${m}-${d}`;
        }
        const y = date.getFullYear();
        const m = String(date.getMonth() + 1).padStart(2, '0');
        const d = String(date.getDate()).padStart(2, '0');
        return `${y}-${m}-${d}`;
      },
    },
    HtmlService: {
      createHtmlOutput: (html) => ({
        setWidth() { return this; },
        setHeight() { return this; },
        html,
      }),
    },
  };

  vm.createContext(context);
  vm.runInContext(GS_SOURCE, context, { filename: 'setup_scheduled_sheet.gs' });
  return { context, ss, alerts, toasts, logs, sheets };
}

/**
 * Evaluates the Google Sheets custom validation formula returned by buildTimeValidationFormula_(row).
 * Supports TRIM, TO_TEXT, ISNUMBER, AND, OR, >=, <, =, and RE2-style (?i) REGEXMATCH.
 */
function evaluateTimeValidationFormula(formula, expectedCellRef, rawValue, displayValue) {
  assert.equal(typeof formula, 'string');
  assert.ok(formula.startsWith('=OR('), `Unexpected formula start: ${formula}`);

  const patternMatch = new RegExp(
    `^=OR\\(` +
      `TRIM\\(TO_TEXT\\(${expectedCellRef}\\)\\)="",` +
      `AND\\(ISNUMBER\\(${expectedCellRef}\\),${expectedCellRef}>=0,${expectedCellRef}<1\\),` +
      `REGEXMATCH\\(TRIM\\(TO_TEXT\\(${expectedCellRef}\\)\\),"(.+)"\\)` +
      `\\)$`,
  ).exec(formula);

  assert.ok(patternMatch, `Formula did not match expected structure for ${expectedCellRef}: ${formula}`);

  const rawPattern = patternMatch[1];
  const flags = rawPattern.startsWith('(?i)') ? 'i' : '';
  const jsPattern = rawPattern.replace(/^\(\?i\)/, '');
  const regex = new RegExp(jsPattern, flags);

  const toText = (v) => {
    if (displayValue !== undefined) return String(displayValue);
    if (v === null || v === undefined) return '';
    if (v === true) return 'TRUE';
    if (v === false) return 'FALSE';
    return String(v);
  };
  const trimmed = toText(rawValue).trim();
  const isSheetsNumber = typeof rawValue === 'number' && Number.isFinite(rawValue);

  if (trimmed === '') return true;
  if (isSheetsNumber && rawValue >= 0 && rawValue < 1) return true;
  return regex.test(trimmed);
}

test('setupScheduledTab creates CUSTOM_FORMULA time validation referencing H2 on a fresh sheet', () => {
  const { context, sheets } = loadAppsScript();
  context.setupScheduledTab();

  const sheet = sheets.get('Scheduled');
  assert.ok(sheet, 'Scheduled sheet should be created');

  const h2Rule = sheet.getRange('H2').getDataValidation();
  assert.ok(h2Rule);
  assert.equal(h2Rule.getCriteriaType(), DataValidationCriteria.CUSTOM_FORMULA);
  assert.equal(h2Rule.getAllowInvalid(), false);
  const h2Formula = h2Rule.getCriteriaValues()[0];
  assert.ok(h2Formula.includes('H2'), `Expected H2 in formula: ${h2Formula}`);
  assert.ok(!h2Formula.includes('H3'), `Expected H2 (not H3) in formula: ${h2Formula}`);

  const h3Rule = sheet.getRange('H3').getDataValidation();
  assert.equal(h3Rule.getCriteriaType(), DataValidationCriteria.CUSTOM_FORMULA);
  assert.ok(h3Rule.getCriteriaValues()[0].includes('H3'));

  const h200Rule = sheet.getRange('H200').getDataValidation();
  assert.equal(h200Rule.getCriteriaType(), DataValidationCriteria.CUSTOM_FORMULA);
  assert.ok(h200Rule.getCriteriaValues()[0].includes('H200'));
});

test('all 1,440 minutes saved by saveScheduledMessage pass validation formula and encodeMessagesV2', async () => {
  const { context, sheets } = loadAppsScript();
  context.setupScheduledTab();
  const sheet = sheets.get('Scheduled');
  const h2Formula = sheet.getRange('H2').getDataValidation().getCriteriaValues()[0];

  const formulaRows = [EASY_HEADERS];
  const formattedRows = [EASY_HEADERS];

  for (let h = 0; h < 24; h++) {
    for (let m = 0; m < 60; m++) {
      const hhmm = `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
      const formatted = context.formatTime12h_(hhmm);
      if (hhmm === '20:30') assert.equal(formatted, '8:30 PM');
      if (hhmm === '00:00') assert.equal(formatted, '12:00 AM');
      if (hhmm === '12:00') assert.equal(formatted, '12:00 PM');
      if (hhmm === '08:45') assert.equal(formatted, '8:45 AM');

      assert.equal(
        evaluateTimeValidationFormula(h2Formula, 'H2', formatted, formatted),
        true,
        `Validation failed for ${hhmm} -> "${formatted}"`,
      );

      formulaRows.push([true, 'Title', 'Body', 'Both', '2027-01-15', '', '', formatted, 'Normal', 'None']);
      formattedRows.push(['TRUE', 'Title', 'Body', 'Both', '2027-01-15', '', '', formatted, 'Normal', 'None']);
    }
  }

  // Also test actual saveScheduledMessage for representative edge cases including 20:30.
  for (const time of ['00:00', '08:45', '12:00', '20:30', '23:59']) {
    const res = context.saveScheduledMessage({
      title: 'Test ' + time,
      message: 'Body ' + time,
      delivery: 'Both',
      mode: 'date',
      startDate: '2027-01-15',
      endDate: '',
      days: '',
      time,
      allDay: false,
      style: 'Normal',
      openScreen: 'None',
      active: false,
    });
    const rule = sheet.getRange(res.row, 8).getDataValidation();
    const val = sheet.getRange(res.row, 8).getDisplayValue();
    assert.equal(
      evaluateTimeValidationFormula(rule.getCriteriaValues()[0], `H${res.row}`, val, val),
      true,
      `Saved row ${res.row} (${time} -> ${val}) failed validation`,
    );
  }

  // encodeMessagesV2 enforces a 256 KB payload limit, so verify all 1,440 rows in batches of 240.
  const allScheduled = [];
  for (let offset = 1; offset < formulaRows.length; offset += 240) {
    const encoded = await encodeMessagesV2(
      EVERGREEN_ROWS,
      [EASY_HEADERS, ...formulaRows.slice(offset, offset + 240)],
      [EASY_HEADERS, ...formattedRows.slice(offset, offset + 240)],
    );
    const parsed = JSON.parse(encoded.v2Body);
    allScheduled.push(...parsed.scheduled);
  }
  assert.equal(allScheduled.length, 1440);
  assert.equal(allScheduled[0].time, '00:00');
  assert.equal(allScheduled[8 * 60 + 45].time, '08:45');
  assert.equal(allScheduled[12 * 60].time, '12:00');
  assert.equal(allScheduled[20 * 60 + 30].time, '20:30');
  assert.equal(allScheduled[23 * 60 + 59].time, '23:59');
});

test('custom validation formula accepts valid manual formats and rejects invalid inputs', () => {
  const { context, sheets } = loadAppsScript();
  context.setupScheduledTab();
  const sheet = sheets.get('Scheduled');
  const h2Formula = sheet.getRange('H2').getDataValidation().getCriteriaValues()[0];

  const validCases = [
    ['All day', 'All day'],
    ['all-day', 'all-day'],
    ['anytime', 'anytime'],
    ['8:30 PM', '8:30 PM'],
    ['8 PM', '8 PM'],
    ['08:30 am', '08:30 am'],
    ['12pm', '12pm'],
    ['20:30', '20:30'],
    ['08:45', '08:45'],
    ['0:00', '0:00'],
    ['23:59', '23:59'],
    ['', ''],
    ['   ', '   '],
    [0, '0'],
    [0.5, '0.5'],
    [(20 * 60 + 30) / 1440, '0.8541666667'],
  ];

  for (const [raw, disp] of validCases) {
    assert.equal(
      evaluateTimeValidationFormula(h2Formula, 'H2', raw, disp),
      true,
      `Expected valid: ${JSON.stringify(raw)}`,
    );
  }

  const invalidCases = [
    ['25:00', '25:00'],
    ['24:00', '24:00'],
    ['13:00 PM', '13:00 PM'],
    ['0:30 AM', '0:30 AM'],
    ['0 AM', '0 AM'],
    ['8:60 PM', '8:60 PM'],
    ['8:5 PM', '8:5 PM'],
    ['8:30:00 PM', '8:30:00 PM'],
    ['noon', 'noon'],
    ['abc', 'abc'],
    [1, '1'],
    [-0.1, '-0.1'],
    [46000, '46000'],
    [true, 'TRUE'],
  ];

  for (const [raw, disp] of invalidCases) {
    assert.equal(
      evaluateTimeValidationFormula(h2Formula, 'H2', raw, disp),
      false,
      `Expected invalid: ${JSON.stringify(raw)}`,
    );
  }

  for (const badTime of ['25:00', '12:60', '24:00', 'bad']) {
    assert.throws(() =>
      context.saveScheduledMessage({
        title: 'Bad',
        message: 'Body',
        delivery: 'Both',
        mode: 'date',
        startDate: '2027-01-15',
        time: badTime,
        active: false,
      }),
    );
  }
});

test('fixScheduledTimeValidation preserves existing messages and Active states and normalizes Date serials', () => {
  const sheet = createMockSheet('Scheduled', { maxRows: 220, maxCols: 10 });
  sheet.getRange(1, 1, 1, 10).setValues([EASY_HEADERS]);

  const oldListRule = createDataValidationBuilder()
    .requireValueInList(['All day', '7:00 AM', '8:00 PM', '9:00 PM'], true)
    .setAllowInvalid(true)
    .build();
  sheet.getRange(2, 8, 199, 1).setDataValidation(oldListRule);

  // Row 2: Active message with standard time
  sheet.getRange(2, 1, 1, 10).setValues([
    [true, 'Msg 1', 'Body 1', 'Both', '2027-01-10', '', '', '8:00 PM', 'Normal', 'None'],
  ]);
  // Row 3: Paused message with 8:30 PM string (the reported issue)
  sheet.getRange(3, 1, 1, 10).setValues([
    [false, 'Msg 2', 'Body 2', 'Both', '2027-01-11', '', '', '8:30 PM', 'Important', 'Notices'],
  ]);
  // Row 4: Paused message whose H4 cell is stored as a time-only Date serial displaying "8:30:00 PM"
  sheet.getRange(4, 1, 1, 10).setValues([
    [false, 'Msg 3', 'Body 3', 'Notification', '2027-01-12', '', '', '', 'Normal', 'None'],
  ]);
  sheet._setRawCell(4, 8, new Date(Date.UTC(1899, 11, 30, 14, 30, 0)), {
    display: '8:30:00 PM',
    format: 'h:mm:ss am/pm',
  });

  const { context, toasts } = loadAppsScript(sheet);
  context.fixScheduledTimeValidation();

  // Validation replaced with CUSTOM_FORMULA on H2:H200
  const h3Rule = sheet.getRange('H3').getDataValidation();
  assert.equal(h3Rule.getCriteriaType(), DataValidationCriteria.CUSTOM_FORMULA);
  assert.equal(
    evaluateTimeValidationFormula(h3Rule.getCriteriaValues()[0], 'H3', '8:30 PM', '8:30 PM'),
    true,
  );

  // Existing rows and Active states completely untouched
  assert.equal(sheet._getCell(2, 1).value, true);
  assert.equal(sheet._getCell(2, 2).value, 'Msg 1');
  assert.equal(sheet._getCell(2, 8).value, '8:00 PM');

  assert.equal(sheet._getCell(3, 1).value, false);
  assert.equal(sheet._getCell(3, 2).value, 'Msg 2');
  assert.equal(sheet._getCell(3, 8).value, '8:30 PM');

  // Row 4 Date serial cleanly normalized to plain text "8:30 PM"
  assert.equal(sheet._getCell(4, 1).value, false);
  assert.equal(sheet._getCell(4, 2).value, 'Msg 3');
  assert.equal(sheet._getCell(4, 8).value, '8:30 PM');
  assert.equal(sheet._getCell(4, 8).format, '@');

  assert.equal(sheet._clearContentCalls.length, 0);
  assert.ok(toasts.some((t) => /preserved/i.test(t.msg)));
});

test('fixScheduledTimeValidation refuses legacy-header sheet without modifying anything', () => {
  const sheet = createMockSheet('Scheduled', { maxRows: 50, maxCols: 10 });
  const legacyHeaders = ['ID', 'Active', 'Schedule', 'When', 'Time', 'Delivery', 'Title', 'Message', 'Style', 'Action'];
  sheet.getRange(1, 1, 1, 10).setValues([legacyHeaders]);
  const oldRule = createDataValidationBuilder().requireValueInList(['8:00 PM'], true).build();
  sheet._setRawCell(2, 1, 'old-1');
  sheet._setRawCell(2, 5, '8:30 PM', { validation: oldRule });

  const { context, alerts } = loadAppsScript(sheet);
  context.fixScheduledTimeValidation();

  assert.equal(alerts.length, 1);
  assert.equal(sheet._getCell(2, 5).validation.getCriteriaType(), DataValidationCriteria.VALUE_IN_LIST);
  assert.equal(sheet._clearContentCalls.length, 0);
  assert.equal(sheet._clearValidationCalls.length, 0);
});

test('setupScheduledTab preserves existing Easy-layout rows and guards non-Easy sheets with content', () => {
  // Easy layout with active and paused rows
  const easySheet = createMockSheet('Scheduled', { maxRows: 210, maxCols: 10 });
  easySheet.getRange(1, 1, 1, 10).setValues([EASY_HEADERS]);
  easySheet.getRange(2, 1, 1, 10).setValues([
    [true, 'Existing 1', 'Keep me', 'Both', '2027-01-10', '', '', '8:30 PM', 'Normal', 'None'],
  ]);
  easySheet.getRange(3, 1, 1, 10).setValues([
    [false, 'Existing 2', 'Keep paused', 'Home Card', '2027-01-11', '', '', 'All day', 'Important', 'Notices'],
  ]);

  const easyRun = loadAppsScript(easySheet);
  easyRun.context.setupScheduledTab();

  assert.equal(easySheet._clearContentCalls.length, 0);
  assert.equal(easySheet._getCell(2, 1).value, true);
  assert.equal(easySheet._getCell(3, 1).value, false);
  assert.equal(easySheet._getCell(2, 8).value, '8:30 PM');
  assert.equal(
    easySheet.getRange('H2').getDataValidation().getCriteriaType(),
    DataValidationCriteria.CUSTOM_FORMULA,
  );

  // Non-easy layout with existing row content must refuse to clearContent()
  const otherSheet = createMockSheet('Scheduled', { maxRows: 50, maxCols: 10 });
  otherSheet.getRange(1, 1, 1, 10).setValues([
    ['Col1', 'Col2', 'Col3', 'Col4', 'Col5', 'Col6', 'Col7', 'Col8', 'Col9', 'Col10'],
  ]);
  otherSheet.getRange(2, 2).setValue('Do not delete me');

  const otherRun = loadAppsScript(otherSheet);
  otherRun.context.setupScheduledTab();

  assert.equal(otherRun.alerts.length, 1);
  assert.equal(otherSheet._clearContentCalls.length, 0);
  assert.equal(otherSheet._getCell(2, 2).value, 'Do not delete me');
});

test('saveScheduledMessage fixes old list validation on targetRow and handles rows beyond 200', () => {
  const sheet = createMockSheet('Scheduled', { maxRows: 205, maxCols: 10 });
  sheet.getRange(1, 1, 1, 10).setValues([EASY_HEADERS]);

  // Fill row 2 with an existing message, leave row 3 blank with old VALUE_IN_LIST validation
  sheet.getRange(2, 1, 1, 10).setValues([
    [false, 'Row 2', 'Body', 'Both', '2027-01-10', '', '', '8:00 PM', 'Normal', 'None'],
  ]);
  const oldListRule = createDataValidationBuilder()
    .requireValueInList(['All day', '8:00 PM'], true)
    .setAllowInvalid(true)
    .build();
  sheet._setRawCell(3, 8, '', { validation: oldListRule });

  const { context } = loadAppsScript(sheet);
  const resRow3 = context.saveScheduledMessage({
    title: 'Row 3 Test',
    message: 'Check validation replacement',
    delivery: 'Both',
    mode: 'date',
    startDate: '2027-01-15',
    time: '20:30',
    active: false,
  });
  assert.equal(resRow3.row, 3);
  assert.equal(sheet._getCell(3, 1).value, false);
  assert.equal(sheet._getCell(3, 8).value, '8:30 PM');
  const row3Rule = sheet.getRange(3, 8).getDataValidation();
  assert.equal(row3Rule.getCriteriaType(), DataValidationCriteria.CUSTOM_FORMULA);
  assert.ok(row3Rule.getCriteriaValues()[0].includes('H3'));
  assert.equal(
    evaluateTimeValidationFormula(row3Rule.getCriteriaValues()[0], 'H3', '8:30 PM', '8:30 PM'),
    true,
  );

  // Fill rows 4..200 so next save lands on row 201
  for (let r = 4; r <= 200; r++) {
    sheet._setRawCell(r, 2, `Filler ${r}`);
  }
  const resRow201 = context.saveScheduledMessage({
    title: 'Row 201 Test',
    message: 'Beyond 200',
    delivery: 'Notification',
    mode: 'date',
    startDate: '2027-01-16',
    time: '08:45',
    active: false,
  });
  assert.equal(resRow201.row, 201);
  assert.equal(sheet._getCell(201, 1).value, false);
  assert.equal(sheet._getCell(201, 8).value, '8:45 AM');
  const row201Rule = sheet.getRange(201, 8).getDataValidation();
  assert.equal(row201Rule.getCriteriaType(), DataValidationCriteria.CUSTOM_FORMULA);
  assert.ok(row201Rule.getCriteriaValues()[0].includes('H201'));
  assert.equal(
    evaluateTimeValidationFormula(row201Rule.getCriteriaValues()[0], 'H201', '8:45 AM', '8:45 AM'),
    true,
  );
});

test('organizeMessagesTabs migrates all 90 legacy rows into 8 sections + Message Rules and passes encodeMessagesV2', async () => {
  const fallback = JSON.parse(
    fs.readFileSync(new URL('../../assets/data/student_messages_fallback.json', import.meta.url), 'utf8'),
  );
  const legacyRows = [['Occasion', 'Title', 'Message'], ...fallback.evergreen.rows];
  assert.equal(legacyRows.length, 91);

  const messagesSheet = createMockSheet('Messages', { maxRows: 120, maxCols: 8 });
  messagesSheet.getRange(1, 1, legacyRows.length, 3).setValues(legacyRows);
  const { context, sheets } = loadAppsScript(messagesSheet);
  const scheduledSheet = context.ss ? null : null;
  void scheduledSheet;

  const result = context.organizeMessagesTabs();
  assert.equal(result.count, 90);
  assert.equal(result.categories, 8);

  const rulesSheet = sheets.get('Message Rules');
  assert.ok(rulesSheet, 'Message Rules tab should be created');
  const rulesFormula = rulesSheet.getRange(1, 1, 9, 8).getValues();
  const rulesFormatted = rulesSheet.getRange(1, 1, 9, 8).getDisplayValues();
  const msgFormula = messagesSheet.getRange(1, 1, result.lastRow, 8).getValues();
  const msgFormatted = messagesSheet.getRange(1, 1, result.lastRow, 8).getDisplayValues();

  // Verify Shab-e-Meraj rows are adjacent and Other holiday is last.
  const holidayEntries = msgFormula
    .slice(1)
    .filter((r) => typeof r[1] === 'string' && r[1].trim() !== '')
    .filter((r) => !['After class', 'Thursday', 'Friday', 'Saturday', 'Exam Thursday', 'Exam Friday', 'Exam Saturday'].includes(r[1]));
  const merajIndexes = holidayEntries
    .map((r, idx) => (r[1] === 'Shab-e-Meraj' ? idx : -1))
    .filter((i) => i >= 0);
  assert.equal(merajIndexes.length, 2);
  assert.equal(merajIndexes[1] - merajIndexes[0], 1);
  assert.equal(holidayEntries.at(-1)[1], 'Other holiday');

  // Verify full round-trip through encodeMessagesV2.
  const encoded = await encodeMessagesV2(
    msgFormula,
    null,
    null,
    msgFormatted,
    rulesFormula,
    rulesFormatted,
  );
  const v1 = JSON.parse(encoded.v1Body);
  const v2 = JSON.parse(encoded.v2Body);
  assert.equal(v1.rows.length, 90);
  assert.equal(v2.evergreen.rows.length, 90);
  assert.equal(Object.keys(v2.evergreen.rules).length, 8);
  assert.equal(v2.evergreen.rules.Thursday.time, '20:00');
  assert.equal(v2.evergreen.rules.Holidays.holidayMode, 'first_day');

  // Verify idempotency: edits to Message Rules + paused row + override survive a second run.
  rulesSheet.getRange(3, 4).setValue('7:30 PM'); // Thursday
  rulesSheet.getRange(9, 3).setValue('All days'); // Holidays
  const listBefore = context.listEvergreenMessages();
  assert.equal(listBefore.length, 90);
  context.toggleEvergreenMessageActive(listBefore[0].row, false);
  context.updateEvergreenMessage({
    row: listBefore[1].row,
    active: true,
    category: listBefore[1].category,
    title: listBefore[1].title,
    message: listBefore[1].message,
    time: '4:30 PM',
    delivery: 'Both',
    style: 'Important',
    openScreen: 'Notices',
  });

  const second = context.organizeMessagesTabs();
  assert.equal(second.count, 90);
  assert.equal(rulesSheet.getRange(3, 4).getDisplayValue(), '7:30 PM');
  assert.equal(rulesSheet.getRange(9, 3).getDisplayValue(), 'All days');
  const listAfter = context.listEvergreenMessages();
  assert.equal(listAfter[0].active, false);
  assert.equal(listAfter[1].time, '4:30 PM');
  assert.equal(listAfter[1].delivery, 'Both');
  assert.equal(listAfter[1].style, 'Important');
  assert.equal(listAfter[1].openScreen, 'Notices');

  // Verify adding, updating, deleting evergreen messages & saving rules.
  const added = context.saveEvergreenMessage({
    category: 'Friday',
    title: 'Fresh Friday Tip',
    message: 'Check your lab report.',
    time: '09:15',
    delivery: 'Both',
    style: 'Normal',
    openScreen: 'Routine',
    active: true,
  });
  assert.equal(added.section, 'Friday');
  assert.equal(context.listEvergreenMessages().length, 91);

  const afterDel = context.deleteEvergreenMessage(added.row);
  assert.equal(afterDel.length, 90);

  const savedRules = context.saveCategoryRules(
    context.listCategoryRules().map((r) =>
      r.category === 'Saturday' ? { ...r, time: '12:15' } : r,
    ),
  );
  assert.equal(savedRules.find((r) => r.category === 'Saturday').time, '12:15 PM');
});

test('computeLiveEvergreenSlot_, listEvergreenMessages live flags, and makeEvergreenMessageLiveToday swap cleanly', () => {
  const fallback = JSON.parse(
    fs.readFileSync(new URL('../../assets/data/student_messages_fallback.json', import.meta.url), 'utf8'),
  );
  const messagesSheet = createMockSheet('Messages', { maxRows: 130, maxCols: 8 });
  messagesSheet.getRange(1, 1, fallback.evergreen.rows.length + 1, 3).setValues([
    ['Occasion', 'Title', 'Message'],
    ...fallback.evergreen.rows,
  ]);
  const { context } = loadAppsScript(messagesSheet);
  context.organizeMessagesTabs();

  // Verify exact rotation match for Thursday 2026-12-31 (week 2974, 2974 % 12 = 10).
  const dayNum = Math.floor(Date.UTC(2026, 11, 31) / 86400000);
  const thuToday = { iso: '2026-12-31', dayNum, week: Math.floor(dayNum / 7), isoDow: 4 };
  assert.equal(context.computeLiveEvergreenSlot_('Thursday', 12, thuToday), 10);
  assert.equal(context.computeLiveEvergreenSlot_('Exam Thursday', 3, thuToday), 1);

  const items = context.listEvergreenMessages();
  const thursdays = items.filter((x) => x.section === 'Thursday');
  assert.equal(thursdays.length, 12);
  const liveBefore = thursdays.filter((x) => x.isLiveSlot);
  assert.equal(liveBefore.length, 1);

  const editedRow = thursdays[0];
  const prevLive = liveBefore[0];
  assert.notEqual(editedRow.row, prevLive.row);

  context.updateEvergreenMessage({
    row: editedRow.row,
    active: true,
    category: 'Thursday',
    title: 'Pobitro Brihoshpotibar',
    message: 'Ei time ta saber ke dew',
    time: '',
    delivery: '',
    style: '',
    openScreen: '',
  });

  const afterSwap = context.makeEvergreenMessageLiveToday(editedRow.row);
  const thursdaysAfter = afterSwap.filter((x) => x.section === 'Thursday');
  assert.equal(thursdaysAfter.length, 12);
  assert.equal(afterSwap.length, 90);
  const liveAfter = thursdaysAfter.find((x) => x.isLiveSlot);
  assert.equal(liveAfter.row, prevLive.row);
  assert.equal(liveAfter.message, 'Ei time ta saber ke dew');
  assert.equal(
    thursdaysAfter.find((x) => x.row === editedRow.row).message,
    prevLive.message,
  );
});

test('onOpen logs guidance and returns cleanly when called without a UI context', () => {
  const { context, logs } = loadAppsScript();
  context.SpreadsheetApp.getUi = () => {
    throw new Error('Cannot call SpreadsheetApp.getUi() from this context.');
  };
  assert.doesNotThrow(() => context.onOpen());
  assert.equal(logs.length, 1);
  assert.match(logs[0], /open or refresh the Google Sheet/i);
});

test('saveScheduledMessage writes exact YYYY-MM-DD strings, rejects invalid dates, and round-trips cleanly', async () => {
  const { context, sheets } = loadAppsScript();
  context.setupScheduledTab();
  const sheet = sheets.get('Scheduled');

  const saved = context.saveScheduledMessage({
    title: 'Happy New Year 2027!',
    message: 'Make 2027 count.',
    delivery: 'Both',
    mode: 'date',
    startDate: '2027-01-01',
    endDate: '2027-01-03',
    time: '11:00',
    allDay: false,
    style: 'Celebration',
    openScreen: 'Home',
    active: true,
  });

  assert.equal(sheet._getCell(saved.row, 5).value, '2027-01-01');
  assert.equal(typeof sheet._getCell(saved.row, 5).value, 'string');
  assert.equal(sheet._getCell(saved.row, 6).value, '2027-01-03');
  assert.equal(typeof sheet._getCell(saved.row, 6).value, 'string');

  assert.throws(() =>
    context.saveScheduledMessage({
      title: 'Bad Start',
      message: 'Body',
      delivery: 'Both',
      mode: 'date',
      startDate: '2027-02-30',
      time: '11:00',
      active: true,
    }),
  );
  assert.throws(() =>
    context.saveScheduledMessage({
      title: 'Bad End',
      message: 'Body',
      delivery: 'Both',
      mode: 'date',
      startDate: '2027-01-01',
      endDate: '2027-02-30',
      time: '11:00',
      active: true,
    }),
  );

  const listed = context.listScheduledMessages();
  assert.equal(listed.length, 1);
  assert.equal(listed[0].startDate, '2027-01-01');
  assert.equal(listed[0].endDate, '2027-01-03');

  const formulaRows = [
    EASY_HEADERS,
    sheet.getRange(saved.row, 1, 1, 10).getValues()[0],
  ];
  const formattedRows = [
    EASY_HEADERS,
    sheet.getRange(saved.row, 1, 1, 10).getDisplayValues()[0],
  ];
  const encoded = await encodeMessagesV2(EVERGREEN_ROWS, formulaRows, formattedRows);
  const parsed = JSON.parse(encoded.v2Body);
  assert.equal(parsed.scheduled.length, 1);
  assert.equal(parsed.scheduled[0].schedule, 'date_range');
  assert.equal(parsed.scheduled[0].startDate, '2027-01-01');
  assert.equal(parsed.scheduled[0].endDate, '2027-01-03');
  assert.equal(parsed.scheduled[0].time, '11:00');
});

test('setupScheduledTab upgrades 10-column sheet to 11 columns with Department dropdown and preserves active rows', () => {
  const sheet = createMockSheet('Scheduled', { maxRows: 205, maxCols: 10 });
  sheet.getRange(1, 1, 1, 10).setValues([EASY_HEADERS]);
  sheet.getRange(2, 1, 1, 10).setValues([
    [true, 'Happy New Year 2027!', 'Keep me', 'Both', '2027-01-01', '', '', '11:00 AM', 'Celebration', 'Home'],
  ]);

  const { context } = loadAppsScript(sheet);
  context.setupScheduledTab();

  assert.equal(sheet.getMaxColumns(), 11);
  assert.equal(sheet.getRange('K1').getDisplayValue(), 'Department');
  assert.equal(sheet._getCell(2, 1).value, true);
  assert.equal(sheet._getCell(2, 2).value, 'Happy New Year 2027!');
  assert.equal(sheet.getRange('K2').getDisplayValue(), 'All');

  const deptRule = sheet.getRange('K2').getDataValidation();
  assert.ok(deptRule);
  assert.equal(deptRule.getCriteriaType(), DataValidationCriteria.VALUE_IN_LIST);
  assert.equal(deptRule.getAllowInvalid(), true);
  const options = deptRule.getCriteriaValues()[0];
  assert.equal(options[0], 'All');
  assert.ok(options.includes('CSE'));
  assert.ok(options.includes('EEE'));
  assert.ok(options.includes('BBA'));
  assert.equal(sheet._getCell(2, 11).format, '@');
  assert.equal(sheet._clearContentCalls.length, 0);
});

test('saveScheduledMessage writes Department to column K and round-trips into targetedScheduled', async () => {
  const { context, sheets } = loadAppsScript();
  context.setupScheduledTab();
  const sheet = sheets.get('Scheduled');

  const saved = context.saveScheduledMessage({
    title: 'CSE Townhall',
    message: 'Meet at room 7A01.',
    delivery: 'Both',
    mode: 'date',
    startDate: '2027-01-15',
    time: '14:00',
    style: 'Important',
    openScreen: 'Notices',
    department: 'CSE',
    active: true,
  });

  assert.equal(sheet._getCell(saved.row, 11).value, 'CSE');
  assert.equal(sheet._getCell(saved.row, 11).format, '@');

  const listed = context.listScheduledMessages();
  assert.equal(listed.length, 1);
  assert.equal(listed[0].department, 'CSE');

  const header11 = [...EASY_HEADERS, 'Department'];
  const formulaRows = [
    header11,
    sheet.getRange(saved.row, 1, 1, 11).getValues()[0],
  ];
  const formattedRows = [
    header11,
    sheet.getRange(saved.row, 1, 1, 11).getDisplayValues()[0],
  ];
  const encoded = await encodeMessagesV2(EVERGREEN_ROWS, formulaRows, formattedRows);
  const parsed = JSON.parse(encoded.v2Body);
  assert.equal(parsed.scheduled.length, 0);
  assert.equal(parsed.targetedScheduled.length, 1);
  assert.deepEqual(parsed.targetedScheduled[0].departments, ['cse']);
  assert.equal(parsed.targetedScheduled[0].title, 'CSE Townhall');
});
