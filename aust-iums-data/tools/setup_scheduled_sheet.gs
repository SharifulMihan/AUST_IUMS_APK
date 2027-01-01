/**
 * Amraust Message Studio for Google Sheets (Scheduled + Message Rules + Messages)
 *
 * Setup (one time):
 * 1. Open your AmrAUST Schedules Google Sheet.
 * 2. Go to Extensions -> Apps Script.
 * 3. Paste this entire file into Code.gs and click Save.
 * 4. Run "organizeMessagesTabs" to create "Message Rules" and cleanly organize "Messages"
 *    into 8 color-coded categories (preserving every existing message & leaving "Scheduled" untouched).
 *    Run "fixScheduledTimeValidation" if only the Scheduled tab's Time column needs fixing.
 *    Run "setupScheduledTab" only when setting up a brand-new Scheduled tab.
 * 5. Refresh your Google Sheet — the "Amraust" menu gives you easy popup forms for
 *    both Scheduled Announcements and Evergreen Messages + Category Rules.
 */

var EASY_HEADERS = [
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
  'Department',
];

var DEFAULT_DEPARTMENT_OPTIONS = ['All', 'CSE', 'EEE', 'CE', 'ME', 'IPE', 'TE', 'ARCH', 'BBA'];
var DEPARTMENT_HELP_TEXT =
  'Pick All, a department (e.g. CSE), or comma-separated departments (e.g. CSE, EEE).';

var DELIVERY_OPTIONS = ['Notification', 'Home Card', 'Both'];
var DAY_OPTIONS = ['Daily', 'Weekdays', 'Weekend', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
var TIME_HELP_TEXT = 'Enter a Dhaka time like 8:30 PM, 20:30, or All day (Home Card only).';
var STYLE_OPTIONS = ['Normal', 'Important', 'Celebration'];
var OPEN_OPTIONS = [
  'None',
  'Notices',
  'Exams',
  'Payments',
  'Bus',
  'Clubs',
  'Routine',
  'Holidays',
  'Quizzes',
  'Results',
  'All Routines',
  'Notifications',
  'Settings',
  'Home',
  'More',
];

var MESSAGE_RULES_HEADERS = [
  'Active',
  'Category',
  'When',
  'Time',
  'Delivery',
  'Style',
  'Open',
  'Notes',
];

var ORGANIZED_MESSAGES_HEADERS = [
  'Active',
  'Category',
  'Title',
  'Message',
  'Time',
  'Delivery',
  'Style',
  'Open',
];

var CATEGORY_SECTIONS = [
  {
    key: 'After class',
    banner: '▪ AFTER CLASS — Rotates on class days after your last class',
    bannerBg: '#E1F3E7',
    bannerFg: '#0F5132',
    pillBg: '#EDF8F1',
    rowAltBg: '#F9FCFA',
    whenOptions: ['After last class', 'Weekdays', 'Daily', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu'],
    defaultRule: {
      active: true,
      when: 'After last class',
      time: '',
      delivery: 'Home Card',
      style: 'Normal',
      open: 'Routine',
      notes: 'Shows on Home after the last class on class days. Leave Time blank unless sending a notification.',
    },
  },
  {
    key: 'Thursday',
    banner: '▪ THURSDAY — Weekly Thursday evening kickoff before the weekend',
    bannerBg: '#EDE9FE',
    bannerFg: '#4C1D95',
    pillBg: '#F5F3FF',
    rowAltBg: '#FBFAFF',
    whenOptions: ['Thu', 'Wed, Thu', 'Weekdays', 'Daily'],
    defaultRule: {
      active: true,
      when: 'Thu',
      time: '8:00 PM',
      delivery: 'Notification',
      style: 'Normal',
      open: 'None',
      notes: 'Pobitro Brihoshpotibar evening message.',
    },
  },
  {
    key: 'Friday',
    banner: '▪ FRIDAY — Weekly Friday revision & recharge',
    bannerBg: '#DCFCE7',
    bannerFg: '#14532D',
    pillBg: '#F0FDF4',
    rowAltBg: '#F9FEFB',
    whenOptions: ['Fri', 'Fri, Sat', 'Weekend', 'Daily'],
    defaultRule: {
      active: true,
      when: 'Fri',
      time: '10:00 AM',
      delivery: 'Both',
      style: 'Normal',
      open: 'None',
      notes: 'Friday notification and Home Today card.',
    },
  },
  {
    key: 'Saturday',
    banner: '▪ SATURDAY — Weekly Saturday hobbies, clubs & rest',
    bannerBg: '#E0F2FE',
    bannerFg: '#0C4A6E',
    pillBg: '#F0F9FF',
    rowAltBg: '#F8FCFF',
    whenOptions: ['Sat', 'Fri, Sat', 'Weekend', 'Daily'],
    defaultRule: {
      active: true,
      when: 'Sat',
      time: '11:00 AM',
      delivery: 'Both',
      style: 'Normal',
      open: 'None',
      notes: 'Saturday notification and Home Today card.',
    },
  },
  {
    key: 'Exam Thursday',
    banner: '▪ EXAM THURSDAY — Replaces Thursday during Midterm / Final weeks',
    bannerBg: '#FEF3C7',
    bannerFg: '#78350F',
    pillBg: '#FFFBEB',
    rowAltBg: '#FFFDF5',
    whenOptions: ['Exam Thu', 'Thu', 'Wed, Thu', 'Daily'],
    defaultRule: {
      active: true,
      when: 'Exam Thu',
      time: '8:00 PM',
      delivery: 'Notification',
      style: 'Normal',
      open: 'Exams',
      notes: 'Used automatically instead of Thursday during ongoing major exams.',
    },
  },
  {
    key: 'Exam Friday',
    banner: '▪ EXAM FRIDAY — Replaces Friday during Midterm / Final weeks',
    bannerBg: '#FFEDD5',
    bannerFg: '#7C2D12',
    pillBg: '#FFF7ED',
    rowAltBg: '#FFFCF7',
    whenOptions: ['Exam Fri', 'Fri', 'Fri, Sat', 'Daily'],
    defaultRule: {
      active: true,
      when: 'Exam Fri',
      time: '10:00 AM',
      delivery: 'Both',
      style: 'Normal',
      open: 'Exams',
      notes: 'Used automatically instead of Friday during ongoing major exams.',
    },
  },
  {
    key: 'Exam Saturday',
    banner: '▪ EXAM SATURDAY — Replaces Saturday during Midterm / Final weeks',
    bannerBg: '#FFE4E6',
    bannerFg: '#881337',
    pillBg: '#FFF1F2',
    rowAltBg: '#FFF9FA',
    whenOptions: ['Exam Sat', 'Sat', 'Fri, Sat', 'Daily'],
    defaultRule: {
      active: true,
      when: 'Exam Sat',
      time: '11:00 AM',
      delivery: 'Both',
      style: 'Normal',
      open: 'Exams',
      notes: 'Used automatically instead of Saturday during ongoing major exams.',
    },
  },
  {
    key: 'Holidays',
    banner: '▪ HOLIDAYS — Campus breaks & festivals (grouped by holiday name; "Other holiday" is fallback)',
    bannerBg: '#CCFBF1',
    bannerFg: '#134E4A',
    pillBg: '#F0FDFA',
    rowAltBg: '#F8FEFC',
    whenOptions: ['First day', 'All days'],
    defaultRule: {
      active: true,
      when: 'First day',
      time: '10:00 AM',
      delivery: 'Notification',
      style: 'Celebration',
      open: 'Holidays',
      notes: 'Pick "First day" (once per break) or "All days" (every day of the break).',
    },
  },
];

var BLANK_ROWS_PER_SECTION = 2;

function onOpen() {
  var ui;
  try {
    ui = SpreadsheetApp.getUi();
  } catch (err) {
    if (typeof Logger !== 'undefined' && Logger.log) {
      Logger.log(
        'onOpen() runs automatically when you open or refresh the Google Sheet — no need to run it manually from the Apps Script editor.'
      );
    }
    return;
  }
  ui
    .createMenu('Amraust')
    .addItem('+ New Scheduled Message', 'openNewMessageDialog')
    .addItem('Manage Scheduled Messages', 'openManageMessagesDialog')
    .addSeparator()
    .addItem('+ Add Evergreen Message', 'openAddEvergreenDialog')
    .addItem('Manage Evergreen Messages', 'openManageEvergreenDialog')
    .addItem('Make Selected Row Live Today', 'makeSelectedMessageLiveToday')
    .addItem('Edit Category Rules', 'openEditRulesDialog')
    .addSeparator()
    .addItem('Organize & Style Messages Tabs', 'organizeMessagesTabs')
    .addItem('Fix Time Validation', 'fixScheduledTimeValidation')
    .addItem('Setup / Reset Scheduled Columns', 'setupScheduledTab')
    .addToUi();
}

function getSectionByKey_(key) {
  var lower = String(key || '').trim().toLowerCase();
  for (var i = 0; i < CATEGORY_SECTIONS.length; i++) {
    if (CATEGORY_SECTIONS[i].key.toLowerCase() === lower) {
      return CATEGORY_SECTIONS[i];
    }
  }
  return CATEGORY_SECTIONS[CATEGORY_SECTIONS.length - 1];
}

function isNonHolidayCategory_(category) {
  var lower = String(category || '').trim().toLowerCase();
  for (var i = 0; i < CATEGORY_SECTIONS.length - 1; i++) {
    if (CATEGORY_SECTIONS[i].key.toLowerCase() === lower) return true;
  }
  return false;
}

function listDepartmentOptions_(ss) {
  var out = ['All'];
  var seen = { all: true };
  function addCode(raw) {
    var code = String(raw || '').trim().toUpperCase();
    var lower = code.toLowerCase();
    if (!code || seen[lower]) return;
    seen[lower] = true;
    out.push(code);
  }
  for (var i = 1; i < DEFAULT_DEPARTMENT_OPTIONS.length; i++) {
    addCode(DEFAULT_DEPARTMENT_OPTIONS[i]);
  }
  var book = ss || (typeof SpreadsheetApp !== 'undefined' ? SpreadsheetApp.getActiveSpreadsheet() : null);
  var deptSheet = book && book.getSheetByName ? book.getSheetByName('Departments') : null;
  if (deptSheet && deptSheet.getLastRow() >= 2) {
    var vals = deptSheet.getRange(2, 1, deptSheet.getLastRow() - 1, 1).getDisplayValues();
    for (var j = 0; j < vals.length; j++) {
      addCode(vals[j][0]);
    }
  }
  return out;
}

function ensureScheduledColumns_(sheet) {
  if (!sheet || !sheet.getMaxColumns) return;
  var maxCols = sheet.getMaxColumns();
  if (maxCols < EASY_HEADERS.length && sheet.insertColumnsAfter) {
    sheet.insertColumnsAfter(maxCols, EASY_HEADERS.length - maxCols);
  }
}

function buildDepartmentValidation_(ss) {
  return SpreadsheetApp.newDataValidation()
    .requireValueInList(listDepartmentOptions_(ss), true)
    .setAllowInvalid(true)
    .setHelpText(DEPARTMENT_HELP_TEXT)
    .build();
}

function applyDepartmentValidation_(sheet, lastRow, ss) {
  var endRow = Math.max(200, lastRow || sheet.getLastRow(), 2);
  var numRows = endRow - 1;
  var deptRange = sheet.getRange(2, 11, numRows, 1);
  deptRange.setNumberFormat('@');
  deptRange.setDataValidation(buildDepartmentValidation_(ss));
}

function ensureRowDepartmentValidation_(sheet, row, ss) {
  sheet.getRange(row, 11).setNumberFormat('@');
  sheet.getRange(row, 11).setDataValidation(buildDepartmentValidation_(ss));
}

function isEasyHeaderRow_(headers) {
  if (!Array.isArray(headers) || headers.length < 10) return false;
  var baseOk = EASY_HEADERS.slice(0, 10).every(function (expected, i) {
    var actual = String(headers[i] || '').trim().toLowerCase().replace(/\s+/g, ' ');
    var target = expected.toLowerCase();
    if (i === 4) return actual === target || actual === 'date';
    if (i === 9) return actual === target || actual === 'action';
    return actual === target;
  });
  if (!baseOk) return false;
  if (headers.length >= 11) {
    var col10 = String(headers[10] || '').trim().toLowerCase().replace(/\s+/g, ' ');
    return col10 === '' || col10 === 'department' || col10 === 'departments';
  }
  return true;
}

function buildTimeValidationFormula_(row, colLetter) {
  var col = colLetter || 'H';
  var cell = col + row;
  return (
    '=OR(' +
    'TRIM(TO_TEXT(' + cell + '))="",' +
    'AND(ISNUMBER(' + cell + '),' + cell + '>=0,' + cell + '<1),' +
    'REGEXMATCH(TRIM(TO_TEXT(' + cell + ')),' +
    '"(?i)^(all(\\s+|-)day|anytime|([01]?[0-9]|2[0-3]):[0-5][0-9]|(0?[1-9]|1[0-2])(:[0-5][0-9])?\\s*(am|pm))$")' +
    ')'
  );
}

function buildTimeValidation_(startRow, colLetter) {
  return SpreadsheetApp.newDataValidation()
    .requireFormulaSatisfied(buildTimeValidationFormula_(startRow, colLetter))
    .setAllowInvalid(false)
    .setHelpText(TIME_HELP_TEXT)
    .build();
}

function normalizeExistingTimeCells_(sheet, startRow, numRows, colIndex) {
  var col = colIndex || 8;
  var range = sheet.getRange(startRow, col, numRows, 1);
  var rawValues = range.getValues();
  var displayValues = range.getDisplayValues();

  for (var i = 0; i < rawValues.length; i++) {
    var rawVal = rawValues[i][0];
    var isTimeSerial =
      (rawVal instanceof Date && !isNaN(rawVal.getTime())) ||
      (typeof rawVal === 'number' && isFinite(rawVal) && rawVal >= 0 && rawVal < 1);
    if (!isTimeSerial) continue;

    var disp = String(displayValues[i][0] || '').trim();
    var clean = disp.replace(/^(\d{1,2}:\d{2}):\d{2}(\s*[AP]M)?$/i, '$1$2').trim();
    if (!clean) continue;

    var cell = sheet.getRange(startRow + i, col);
    cell.setNumberFormat('@');
    cell.setValue(clean);
  }
}

function applyTimeValidation_(sheet, lastRow) {
  var endRow = Math.max(200, lastRow || sheet.getLastRow(), 2);
  var numRows = endRow - 1;
  normalizeExistingTimeCells_(sheet, 2, numRows, 8);
  var timeRange = sheet.getRange(2, 8, numRows, 1);
  timeRange.setNumberFormat('@');
  timeRange.setDataValidation(buildTimeValidation_(2, 'H'));
}

function ensureRowTimeValidation_(sheet, row, colIndex, colLetter) {
  var col = colIndex || 8;
  var letter = colLetter || 'H';
  var timeCell = sheet.getRange(row, col);
  var existingRule = timeCell.getDataValidation();
  var expectedFormula = buildTimeValidationFormula_(row, letter);
  if (
    !existingRule ||
    existingRule.getCriteriaType() !== SpreadsheetApp.DataValidationCriteria.CUSTOM_FORMULA ||
    String((existingRule.getCriteriaValues() || [])[0] || '') !== expectedFormula
  ) {
    timeCell.setDataValidation(buildTimeValidation_(row, letter));
  }
}

function formatTime12h_(rawTime) {
  if (!/^\d{1,2}:\d{2}$/.test(rawTime)) {
    throw new Error('Choose a valid time.');
  }
  var tParts = rawTime.split(':').map(Number);
  var hour = tParts[0];
  var minute = tParts[1];
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    throw new Error('Choose a valid time.');
  }
  var meridiem = hour >= 12 ? 'PM' : 'AM';
  var h12 = hour % 12;
  if (h12 === 0) h12 = 12;
  return h12 + ':' + String(minute).padStart(2, '0') + ' ' + meridiem;
}

function fixScheduledTimeValidation() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  if (!sheet) {
    throw new Error('Scheduled sheet not found.');
  }

  var existingHeaders = sheet.getRange(1, 1, 1, 10).getDisplayValues()[0]
    .map(function (v) { return String(v || '').trim().toLowerCase().replace(/\s+/g, ' '); });
  if (!isEasyHeaderRow_(existingHeaders)) {
    var message =
      'The Scheduled tab does not match the expected column layout ' +
      '(Active | Title | Message | Delivery | Start Date | End Date | Days | Time | Style | Open). ' +
      'No changes were made.';
    try {
      SpreadsheetApp.getUi().alert('Unexpected Scheduled layout', message, SpreadsheetApp.getUi().ButtonSet.OK);
    } catch (err) {
      throw new Error(message);
    }
    return;
  }

  applyTimeValidation_(sheet, Math.max(200, sheet.getLastRow()));
  ss.toast('Time validation updated on Scheduled! Existing messages were preserved.', 'Amraust', 5);
}

function setupScheduledTab() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  var isNewSheet = false;

  if (!sheet) {
    sheet = ss.insertSheet('Scheduled');
    isNewSheet = true;
  }

  ensureScheduledColumns_(sheet);
  var headerReadCols = Math.min(11, sheet.getMaxColumns ? sheet.getMaxColumns() : 11);
  var existingHeaders = sheet.getRange(1, 1, 1, headerReadCols).getDisplayValues()[0]
    .map(function (v) { return String(v || '').trim().toLowerCase().replace(/\s+/g, ' '); });
  var isAlreadyEasy = isEasyHeaderRow_(existingHeaders);
  var isLegacyHeader = existingHeaders[0] === 'id' && existingHeaders[1] === 'active';

  // Protect real data if the user already entered rows in a non-easy layout.
  if (!isAlreadyEasy && !isNewSheet && sheet.getLastRow() >= 2) {
    var existingRange = sheet.getRange(2, 1, sheet.getLastRow() - 1, Math.min(10, headerReadCols));
    var rawRows = existingRange.getValues();
    var dispRows = existingRange.getDisplayValues();
    var hasExistingContent = rawRows.some(function (rawRow, r) {
      var dispRow = dispRows[r] || [];
      for (var c = 1; c < dispRow.length; c++) {
        if (
          String(dispRow[c] || '').trim() !== '' ||
          (rawRow[c] !== '' && rawRow[c] !== null && rawRow[c] !== undefined)
        ) {
          return true;
        }
      }
      var firstDisp = String(dispRow[0] || '').trim().toLowerCase();
      var firstRaw = rawRow[0];
      var isBlankOrUnchecked =
        (firstRaw === '' || firstRaw === null || firstRaw === undefined || firstRaw === false) &&
        (firstDisp === '' || firstDisp === 'false');
      return !isBlankOrUnchecked;
    });
    if (hasExistingContent) {
      var guardMsg = isLegacyHeader
        ? 'Your Scheduled tab still has rows in the old column layout (ID | Active | Schedule | When ...).\n' +
          'Move or clear those rows first, then run "Setup / Reset Scheduled Columns" again so nothing is overwritten.'
        : 'Your Scheduled tab already has rows in another column layout.\n' +
          'Move or clear those rows first, then run "Setup / Reset Scheduled Columns" again so nothing is overwritten.';
      SpreadsheetApp.getUi().alert('Existing rows detected', guardMsg, SpreadsheetApp.getUi().ButtonSet.OK);
      return;
    }
  }

  var lastRow = Math.max(200, sheet.getLastRow());
  var numRows = lastRow - 1;

  // Clear old empty dropdown validations when migrating from blank/legacy layout.
  if (!isAlreadyEasy && !isNewSheet) {
    sheet.getRange(2, 1, numRows, 11).clearDataValidations();
    sheet.getRange(2, 1, numRows, 11).clearContent();
  }

  // Header row styling
  var headerRange = sheet.getRange(1, 1, 1, 11);
  headerRange.setValues([EASY_HEADERS]);
  headerRange
    .setBackground('#0F7039')
    .setFontColor('#FFFFFF')
    .setFontWeight('bold')
    .setFontSize(10)
    .setHorizontalAlignment('left')
    .setVerticalAlignment('middle');
  sheet.setRowHeight(1, 32);
  sheet.setFrozenRows(1);

  // Friendly column widths
  var widths = [68, 200, 300, 120, 118, 118, 130, 100, 112, 120, 125];
  for (var i = 0; i < widths.length; i++) {
    sheet.setColumnWidth(i + 1, widths[i]);
  }

  // Text wrapping & formats
  sheet.getRange(2, 2, numRows, 2).setWrap(true);
  sheet.getRange(2, 5, numRows, 2).setNumberFormat('yyyy-mm-dd');
  sheet.getRange(2, 7, numRows, 1).setNumberFormat('@');
  sheet.getRange(2, 1, numRows, 11).setVerticalAlignment('middle');

  // Checkboxes for Active (A2:A<lastRow>)
  var activeRange = sheet.getRange(2, 1, numRows, 1);
  if (!isAlreadyEasy || isNewSheet) {
    activeRange.insertCheckboxes();
  } else {
    var checkboxRule = SpreadsheetApp.newDataValidation().requireCheckbox().build();
    activeRange.setDataValidation(checkboxRule);
  }

  // Delivery dropdown (D2:D<lastRow>)
  sheet.getRange(2, 4, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireValueInList(DELIVERY_OPTIONS, true)
      .setAllowInvalid(false)
      .build()
  );

  // Calendar date picker for Start Date / End Date (E2:F<lastRow>)
  sheet.getRange(2, 5, numRows, 2).setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireDate()
      .setAllowInvalid(true)
      .setHelpText('Double-click to pick a date from the calendar (or enter YYYY-MM-DD).')
      .build()
  );

  // Days dropdown (G2:G<lastRow> — allows multi-day values like "Sun, Tue")
  sheet.getRange(2, 7, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireValueInList(DAY_OPTIONS, true)
      .setAllowInvalid(true)
      .setHelpText('Pick a preset or type days separated by commas (e.g. Sun, Tue).')
      .build()
  );

  // Time validation (H2:H<lastRow> — accepts any valid 12h/24h Dhaka time, All day, blank, or time serial)
  applyTimeValidation_(sheet, lastRow);

  // Style dropdown (I2:I<lastRow>)
  sheet.getRange(2, 9, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireValueInList(STYLE_OPTIONS, true)
      .setAllowInvalid(false)
      .build()
  );

  // Open screen dropdown (J2:J<lastRow>)
  sheet.getRange(2, 10, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireValueInList(OPEN_OPTIONS, true)
      .setAllowInvalid(false)
      .build()
  );

  // Department dropdown (K2:K<lastRow> — All, CSE, EEE, ..., or comma-separated codes)
  applyDepartmentValidation_(sheet, lastRow, ss);

  // When upgrading an existing 10-column sheet, default populated rows to "All".
  if (isAlreadyEasy && !isNewSheet && sheet.getLastRow() >= 2) {
    var existingRowCount = sheet.getLastRow() - 1;
    var existingBody = sheet.getRange(2, 2, existingRowCount, 10).getDisplayValues();
    for (var er = 0; er < existingBody.length; er++) {
      var hasBody = false;
      for (var ec = 0; ec < 9; ec++) {
        if (String(existingBody[er][ec] || '').trim() !== '') {
          hasBody = true;
          break;
        }
      }
      if (hasBody && String(existingBody[er][9] || '').trim() === '') {
        sheet.getRange(er + 2, 11).setValue('All');
      }
    }
  }

  ss.toast('Scheduled tab is ready! Use Amraust -> + New Scheduled Message.', 'Amraust', 5);
}

function openNewMessageDialog() {
  var html = HtmlService.createHtmlOutput(buildDialogHtml_())
    .setWidth(460)
    .setHeight(670);
  SpreadsheetApp.getUi().showModalDialog(html, 'New Scheduled Message');
}

function isValidIsoDate_(str) {
  var match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(str || '').trim());
  if (!match) return false;
  var y = Number(match[1]);
  var m = Number(match[2]);
  var d = Number(match[3]);
  var dt = new Date(Date.UTC(y, m - 1, d));
  return (
    dt.getUTCFullYear() === y &&
    dt.getUTCMonth() === m - 1 &&
    dt.getUTCDate() === d
  );
}

function saveScheduledMessage(payload) {
  if (!payload || typeof payload !== 'object') {
    throw new Error('Invalid message submission.');
  }

  var title = String(payload.title || '').trim();
  var message = String(payload.message || '').trim();
  if (!title || title.length > 100) throw new Error('Title must be 1 to 100 characters.');
  if (!message || message.length > 300) throw new Error('Message must be 1 to 300 characters.');
  if (title.charAt(0) === '=' || message.charAt(0) === '=') {
    throw new Error('Formulas starting with "=" are not allowed.');
  }

  var delivery = DELIVERY_OPTIONS.indexOf(payload.delivery) >= 0 ? payload.delivery : 'Both';
  var style = STYLE_OPTIONS.indexOf(payload.style) >= 0 ? payload.style : 'Normal';
  var openScreen = OPEN_OPTIONS.indexOf(payload.openScreen) >= 0 ? payload.openScreen : 'None';
  var departmentVal = String(payload.department || '').trim() || 'All';
  if (departmentVal.charAt(0) === '=') {
    throw new Error('Formulas starting with "=" are not allowed.');
  }
  var active = Boolean(payload.active);

  var mode = payload.mode === 'days' ? 'days' : 'date';
  var startVal = '';
  var endVal = '';
  var daysVal = '';

  if (mode === 'days') {
    daysVal = String(payload.days || '').trim();
    if (!daysVal || daysVal.charAt(0) === '=') {
      throw new Error('Pick at least one day of the week.');
    }
  } else {
    var startStr = String(payload.startDate || '').trim();
    var endStr = String(payload.endDate || '').trim();
    if (!isValidIsoDate_(startStr)) {
      throw new Error('Choose a valid Start Date.');
    }
    startVal = startStr;
    if (endStr) {
      if (!isValidIsoDate_(endStr)) {
        throw new Error('Choose a valid End Date.');
      }
      if (endStr < startStr) {
        throw new Error('End Date must be on or after Start Date.');
      }
      endVal = endStr;
    }
  }

  var timeVal = '';
  if (delivery === 'Home Card' && payload.allDay) {
    timeVal = 'All day';
  } else {
    timeVal = formatTime12h_(String(payload.time || '09:00').trim());
  }

  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  if (!sheet) {
    setupScheduledTab();
    sheet = ss.getSheetByName('Scheduled');
  }
  ensureScheduledColumns_(sheet);

  // Find the first row from row 2 onward where Title..Department (cols B..K) are blank.
  var checkRows = Math.max(sheet.getMaxRows() - 1, 1);
  var existing = sheet.getRange(2, 2, checkRows, 10).getDisplayValues();
  var targetRow = -1;
  for (var i = 0; i < existing.length; i++) {
    var isBlank = existing[i].every(function (cell) { return String(cell || '').trim() === ''; });
    if (isBlank) {
      targetRow = i + 2;
      break;
    }
  }
  if (targetRow === -1) {
    targetRow = sheet.getLastRow() + 1;
    sheet.insertRowAfter(sheet.getLastRow());
  }

  // Format date and text columns before writing values.
  sheet.getRange(targetRow, 5, 1, 2).setNumberFormat('yyyy-mm-dd');
  sheet.getRange(targetRow, 7, 1, 2).setNumberFormat('@');
  ensureRowTimeValidation_(sheet, targetRow);
  ensureRowDepartmentValidation_(sheet, targetRow, ss);
  sheet.getRange(targetRow, 1).insertCheckboxes().setValue(active);
  sheet.getRange(targetRow, 2, 1, 10).setValues([[
    title,
    message,
    delivery,
    startVal,
    endVal,
    daysVal,
    timeVal,
    style,
    openScreen,
    departmentVal,
  ]]);

  ss.toast('Saved "' + title + '" to row ' + targetRow + '.', 'Amraust', 4);
  return { row: targetRow };
}

function buildDialogHtml_() {
  var deptOptionsHtml = listDepartmentOptions_(
    typeof SpreadsheetApp !== 'undefined' ? SpreadsheetApp.getActiveSpreadsheet() : null
  ).map(function (o) {
    var label = o === 'All' ? 'All departments' : o;
    return '<option value="' + o.replace(/"/g, '&quot;') + '">' + label.replace(/</g, '&lt;') + '</option>';
  }).join('');
  return [
    '<!DOCTYPE html>',
    '<html><head><base target="_top"><style>',
    '  * { box-sizing: border-box; font-family: "Google Sans", Arial, sans-serif; }',
    '  body { margin: 0; padding: 16px 18px 20px; background: #fbfefc; color: #10201a; font-size: 13px; }',
    '  label { display: block; font-weight: 600; margin: 12px 0 4px; color: #10201a; }',
    '  .row { display: flex; gap: 10px; }',
    '  .col { flex: 1; }',
    '  input[type=text], input[type=date], input[type=time], textarea, select {',
    '    width: 100%; padding: 8px 10px; border: 1px solid #c9dcd0; border-radius: 10px;',
    '    background: #ffffff; color: #10201a; font-size: 13px; outline: none;',
    '  }',
    '  input:focus, textarea:focus, select:focus { border-color: #0f7039; }',
    '  textarea { resize: vertical; min-height: 66px; }',
    '  .counter { font-weight: 400; color: #50635a; float: right; font-size: 11px; }',
    '  .seg { display: flex; background: #e1f3e7; border-radius: 10px; padding: 3px; gap: 3px; }',
    '  .seg button { flex: 1; border: 0; background: transparent; padding: 7px 6px; border-radius: 8px; cursor: pointer; font-weight: 600; color: #10201a; font-size: 12px; }',
    '  .seg button.active { background: #0f7039; color: #fff; }',
    '  .chips { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 6px; }',
    '  .chip { border: 1px solid #c9dcd0; background: #fff; color: #10201a; padding: 5px 10px; border-radius: 999px; cursor: pointer; font-size: 12px; font-weight: 600; }',
    '  .chip.active { background: #0f7039; border-color: #0f7039; color: #fff; }',
    '  .quick { display: flex; gap: 6px; margin-top: 6px; }',
    '  .quick button { border: 0; background: #e1f3e7; color: #0e6b37; padding: 4px 8px; border-radius: 6px; cursor: pointer; font-size: 11px; font-weight: 600; }',
    '  .check { display: flex; align-items: center; gap: 8px; margin-top: 10px; font-weight: 500; }',
    '  .error { color: #b91f2b; background: #fce9ea; padding: 8px 10px; border-radius: 8px; margin-top: 12px; display: none; font-size: 12px; }',
    '  .actions { display: flex; justify-content: flex-end; gap: 8px; margin-top: 16px; }',
    '  .btn { border: 0; padding: 9px 16px; border-radius: 10px; cursor: pointer; font-weight: 700; font-size: 13px; }',
    '  .btn-cancel { background: #e1f3e7; color: #10201a; }',
    '  .btn-save { background: #0f7039; color: #fff; }',
    '  .btn-save:disabled { opacity: 0.6; cursor: wait; }',
    '  .hidden { display: none; }',
    '</style></head><body>',
    '  <label>Title <span class="counter" id="tCount">0/100</span></label>',
    '  <input id="title" type="text" maxlength="100" placeholder="e.g. Registration Open" oninput="updateCounts()" />',
    '  <label>Message <span class="counter" id="mCount">0/300</span></label>',
    '  <textarea id="message" maxlength="300" placeholder="Write the message students will see..." oninput="updateCounts()"></textarea>',
    '  <label>Show where?</label>',
    '  <div class="seg" id="deliverySeg">',
    '    <button type="button" data-val="Notification" onclick="setDelivery(\'Notification\')">Notification</button>',
    '    <button type="button" data-val="Home Card" onclick="setDelivery(\'Home Card\')">Home Card</button>',
    '    <button type="button" data-val="Both" class="active" onclick="setDelivery(\'Both\')">Both</button>',
    '  </div>',
    '  <label>When?</label>',
    '  <div class="seg" id="modeSeg">',
    '    <button type="button" data-val="date" class="active" onclick="setMode(\'date\')">Specific Date(s)</button>',
    '    <button type="button" data-val="days" onclick="setMode(\'days\')">Repeat on Days</button>',
    '  </div>',
    '  <div id="dateSection">',
    '    <div class="row">',
    '      <div class="col"><label>Start Date</label><input id="startDate" type="date" /></div>',
    '      <div class="col"><label>End Date (optional)</label><input id="endDate" type="date" /></div>',
    '    </div>',
    '  </div>',
    '  <div id="daysSection" class="hidden">',
    '    <div class="chips" id="dayChips">',
    '      <button type="button" class="chip" data-day="Sun" onclick="toggleDay(this)">Sun</button>',
    '      <button type="button" class="chip" data-day="Mon" onclick="toggleDay(this)">Mon</button>',
    '      <button type="button" class="chip" data-day="Tue" onclick="toggleDay(this)">Tue</button>',
    '      <button type="button" class="chip" data-day="Wed" onclick="toggleDay(this)">Wed</button>',
    '      <button type="button" class="chip" data-day="Thu" onclick="toggleDay(this)">Thu</button>',
    '      <button type="button" class="chip" data-day="Fri" onclick="toggleDay(this)">Fri</button>',
    '      <button type="button" class="chip" data-day="Sat" onclick="toggleDay(this)">Sat</button>',
    '    </div>',
    '    <div class="quick">',
    '      <button type="button" onclick="pickPreset(\'daily\')">Daily</button>',
    '      <button type="button" onclick="pickPreset(\'weekdays\')">Weekdays (Sun–Thu)</button>',
    '      <button type="button" onclick="pickPreset(\'weekend\')">Weekend (Fri–Sat)</button>',
    '    </div>',
    '  </div>',
    '  <div class="row">',
    '    <div class="col">',
    '      <label>Time (Dhaka)</label>',
    '      <input id="time" type="time" value="09:00" />',
    '    </div>',
    '    <div class="col">',
    '      <label>Style</label>',
    '      <select id="style"><option>Normal</option><option>Important</option><option>Celebration</option></select>',
    '    </div>',
    '  </div>',
    '  <label class="check hidden" id="allDayWrap"><input id="allDay" type="checkbox" onchange="toggleAllDay()" /> All day (Home Card only)</label>',
    '  <label>Tap opens screen</label>',
    '  <select id="openScreen">',
    '    ' + OPEN_OPTIONS.map(function (o) { return '<option>' + o + '</option>'; }).join(''),
    '  </select>',
    '  <label>Department</label>',
    '  <select id="department">',
    '    ' + deptOptionsHtml,
    '  </select>',
    '  <label class="check"><input id="active" type="checkbox" checked /> Active right now</label>',
    '  <div class="error" id="errBox"></div>',
    '  <div class="actions">',
    '    <button type="button" class="btn btn-cancel" onclick="google.script.host.close()">Cancel</button>',
    '    <button type="button" class="btn btn-save" id="saveBtn" onclick="submitMsg()">Save to Sheet</button>',
    '  </div>',
    '<script>',
    '  var delivery = "Both";',
    '  var mode = "date";',
    '  var selectedDays = new Set();',
    '  var today = new Date();',
    '  var iso = today.getFullYear() + "-" + String(today.getMonth()+1).padStart(2,"0") + "-" + String(today.getDate()).padStart(2,"0");',
    '  document.getElementById("startDate").value = iso;',
    '  function updateCounts() {',
    '    document.getElementById("tCount").textContent = document.getElementById("title").value.length + "/100";',
    '    document.getElementById("mCount").textContent = document.getElementById("message").value.length + "/300";',
    '  }',
    '  function setDelivery(val) {',
    '    delivery = val;',
    '    document.querySelectorAll("#deliverySeg button").forEach(function (b) { b.classList.toggle("active", b.dataset.val === val); });',
    '    var wrap = document.getElementById("allDayWrap");',
    '    wrap.classList.toggle("hidden", val !== "Home Card");',
    '    if (val !== "Home Card") {',
    '      document.getElementById("allDay").checked = false;',
    '      document.getElementById("time").disabled = false;',
    '    }',
    '  }',
    '  function toggleAllDay() {',
    '    document.getElementById("time").disabled = document.getElementById("allDay").checked;',
    '  }',
    '  function setMode(val) {',
    '    mode = val;',
    '    document.querySelectorAll("#modeSeg button").forEach(function (b) { b.classList.toggle("active", b.dataset.val === val); });',
    '    document.getElementById("dateSection").classList.toggle("hidden", val !== "date");',
    '    document.getElementById("daysSection").classList.toggle("hidden", val !== "days");',
    '  }',
    '  function toggleDay(btn) {',
    '    var d = btn.dataset.day;',
    '    if (selectedDays.has(d)) selectedDays.delete(d); else selectedDays.add(d);',
    '    btn.classList.toggle("active", selectedDays.has(d));',
    '  }',
    '  function pickPreset(name) {',
    '    var list = name === "daily" ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"] : name === "weekdays" ? ["Sun","Mon","Tue","Wed","Thu"] : ["Fri","Sat"];',
    '    selectedDays = new Set(list);',
    '    document.querySelectorAll("#dayChips .chip").forEach(function (b) { b.classList.toggle("active", selectedDays.has(b.dataset.day)); });',
    '  }',
    '  function showErr(msg) {',
    '    var box = document.getElementById("errBox");',
    '    box.textContent = msg;',
    '    box.style.display = "block";',
    '  }',
    '  function submitMsg() {',
    '    document.getElementById("errBox").style.display = "none";',
    '    var title = document.getElementById("title").value.trim();',
    '    var message = document.getElementById("message").value.trim();',
    '    if (!title) return showErr("Please enter a title.");',
    '    if (!message) return showErr("Please enter a message.");',
    '    var ordered = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"].filter(function (d) { return selectedDays.has(d); });',
    '    var daysText = ordered.length === 7 ? "Daily" : (ordered.join(",") === "Sun,Mon,Tue,Wed,Thu" ? "Weekdays" : (ordered.join(",") === "Fri,Sat" ? "Weekend" : ordered.join(", ")));',
    '    if (mode === "days" && !daysText) return showErr("Pick at least one day.");',
    '    var startDate = document.getElementById("startDate").value;',
    '    var endDate = document.getElementById("endDate").value;',
    '    if (mode === "date" && !startDate) return showErr("Choose a Start Date.");',
    '    if (mode === "date" && endDate && endDate < startDate) return showErr("End Date must be on or after Start Date.");',
    '    var btn = document.getElementById("saveBtn");',
    '    btn.disabled = true; btn.textContent = "Saving...";',
    '    google.script.run',
    '      .withSuccessHandler(function () { google.script.host.close(); })',
    '      .withFailureHandler(function (err) { btn.disabled = false; btn.textContent = "Save to Sheet"; showErr(err.message || String(err)); })',
    '      .saveScheduledMessage({',
    '        title: title, message: message, delivery: delivery, mode: mode,',
    '        startDate: startDate, endDate: endDate, days: daysText,',
    '        time: document.getElementById("time").value,',
    '        allDay: document.getElementById("allDay").checked,',
    '        style: document.getElementById("style").value,',
    '        openScreen: document.getElementById("openScreen").value,',
    '        department: document.getElementById("department").value,',
    '        active: document.getElementById("active").checked',
    '      });',
    '  }',
    '</script></body></html>',
  ].join('\n');
}

function openManageMessagesDialog() {
  var html = HtmlService.createHtmlOutput(buildManageDialogHtml_())
    .setWidth(520)
    .setHeight(620);
  SpreadsheetApp.getUi().showModalDialog(html, 'Manage Scheduled Messages');
}

function formatIsoDateCell_(rawVal, displayVal, tz) {
  if (rawVal instanceof Date && !isNaN(rawVal.getTime())) {
    return Utilities.formatDate(rawVal, tz, 'yyyy-MM-dd');
  }
  var txt = String(displayVal || '').trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(txt)) return txt;
  return txt;
}

function validateScheduledRow_(sheet, rowNumber) {
  var n = Number(rowNumber);
  if (!Number.isInteger(n) || n < 2 || n > sheet.getMaxRows()) {
    throw new Error('Invalid row number.');
  }
  return n;
}

function listScheduledMessages() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  if (!sheet || sheet.getLastRow() < 2) return [];

  var rowCount = sheet.getLastRow() - 1;
  var readCols = Math.min(11, Math.max(10, sheet.getMaxColumns ? sheet.getMaxColumns() : 11));
  var rawValues = sheet.getRange(2, 1, rowCount, readCols).getValues();
  var displayValues = sheet.getRange(2, 1, rowCount, readCols).getDisplayValues();
  var tz = ss.getSpreadsheetTimeZone() || Session.getScriptTimeZone() || 'Asia/Dhaka';
  var todayIso = Utilities.formatDate(new Date(), tz, 'yyyy-MM-dd');
  var items = [];

  for (var i = 0; i < rawValues.length; i++) {
    var raw = rawValues[i];
    var disp = displayValues[i];
    var restBlank = true;
    for (var col = 1; col < readCols; col++) {
      if (String(disp[col] || '').trim() !== '') {
        restBlank = false;
        break;
      }
    }
    if (restBlank) continue;

    var active = raw[0] === true || ['true', 'yes', '1'].indexOf(String(disp[0] || '').trim().toLowerCase()) >= 0;
    var title = String(disp[1] || '').trim();
    var message = String(disp[2] || '').trim();
    var delivery = String(disp[3] || '').trim();
    var startDate = formatIsoDateCell_(raw[4], disp[4], tz);
    var endDate = formatIsoDateCell_(raw[5], disp[5], tz);
    var days = String(disp[6] || '').trim();
    var time = String(disp[7] || '').trim();
    var style = String(disp[8] || 'Normal').trim() || 'Normal';
    var openScreen = String(disp[9] || 'None').trim() || 'None';
    var department = readCols >= 11 ? (String(disp[10] || '').trim() || 'All') : 'All';

    var refDate = endDate || startDate;
    var isPast = days === '' && /^\d{4}-\d{2}-\d{2}$/.test(refDate) && refDate < todayIso;

    items.push({
      row: i + 2,
      active: active,
      title: title || '(Untitled)',
      message: message,
      delivery: delivery || 'Both',
      startDate: startDate,
      endDate: endDate,
      days: days,
      time: time,
      style: style,
      openScreen: openScreen,
      department: department,
      isPast: isPast,
    });
  }

  return items;
}

function toggleScheduledMessageActive(rowNumber, nextActive) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  if (!sheet) throw new Error('Scheduled sheet not found.');
  var row = validateScheduledRow_(sheet, rowNumber);
  var flag = Boolean(nextActive);
  sheet.getRange(row, 1).setValue(flag);
  var title = String(sheet.getRange(row, 2).getDisplayValue() || 'message').trim();
  ss.toast((flag ? 'Resumed "' : 'Paused "') + title + '".', 'Amraust', 3);
  return listScheduledMessages();
}

function deleteScheduledMessage(rowNumber) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  if (!sheet) throw new Error('Scheduled sheet not found.');
  var row = validateScheduledRow_(sheet, rowNumber);
  var title = String(sheet.getRange(row, 2).getDisplayValue() || 'message').trim();
  var clearCols = Math.min(10, Math.max(9, (sheet.getMaxColumns ? sheet.getMaxColumns() : 11) - 1));
  sheet.getRange(row, 1).setValue(false);
  sheet.getRange(row, 2, 1, clearCols).clearContent();
  ss.toast('Deleted "' + title + '" (row ' + row + ').', 'Amraust', 4);
  return listScheduledMessages();
}

function clearScheduledMessages(mode) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Scheduled');
  if (!sheet) return [];
  var items = listScheduledMessages();
  var targets = mode === 'all'
    ? items
    : items.filter(function (item) { return item.isPast; });
  var clearCols = Math.min(10, Math.max(9, (sheet.getMaxColumns ? sheet.getMaxColumns() : 11) - 1));
  for (var i = 0; i < targets.length; i++) {
    var row = targets[i].row;
    sheet.getRange(row, 1).setValue(false);
    sheet.getRange(row, 2, 1, clearCols).clearContent();
  }
  ss.toast(
    targets.length === 0
      ? 'No matching messages to clear.'
      : 'Cleared ' + targets.length + (mode === 'all' ? ' message(s).' : ' expired message(s).'),
    'Amraust',
    4
  );
  return listScheduledMessages();
}

function buildManageDialogHtml_() {
  return [
    '<!DOCTYPE html>',
    '<html><head><base target="_top"><style>',
    '  * { box-sizing: border-box; font-family: "Google Sans", Arial, sans-serif; }',
    '  body { margin: 0; padding: 14px 16px 18px; background: #fbfefc; color: #10201a; font-size: 13px; }',
    '  .topbar { display: flex; align-items: center; justify-content: space-between; gap: 8px; padding-bottom: 12px; border-bottom: 1px solid #d8e9de; flex-wrap: wrap; }',
    '  .count { font-weight: 700; color: #10201a; font-size: 13px; }',
    '  .bar-actions { display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }',
    '  button { font-family: inherit; cursor: pointer; border: 0; border-radius: 8px; font-weight: 600; font-size: 12px; padding: 6px 10px; }',
    '  button:disabled { opacity: 0.55; cursor: wait; }',
    '  .btn-primary { background: #0f7039; color: #fff; }',
    '  .btn-soft { background: #e1f3e7; color: #10201a; }',
    '  .btn-danger-soft { background: #fce9ea; color: #b91f2b; }',
    '  .btn-danger { background: #b91f2b; color: #fff; }',
    '  .list { margin-top: 12px; display: flex; flex-direction: column; gap: 10px; max-height: 455px; overflow-y: auto; padding-right: 2px; }',
    '  .card { background: #f0f8f3; border: 1px solid #d8e9de; border-radius: 14px; padding: 12px; }',
    '  .card.paused { opacity: 0.72; }',
    '  .card-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 8px; }',
    '  .title { font-weight: 700; font-size: 14px; color: #10201a; word-break: break-word; }',
    '  .badge { font-size: 11px; font-weight: 700; padding: 2px 8px; border-radius: 999px; white-space: nowrap; }',
    '  .b-active { background: #0f7039; color: #fff; }',
    '  .b-paused { background: #d8e9de; color: #50635a; }',
    '  .b-expired { background: #ffe645; color: #10201a; }',
    '  .msg { margin-top: 4px; color: #50635a; font-size: 12.5px; line-height: 1.35; word-break: break-word; }',
    '  .meta { margin-top: 8px; display: flex; flex-wrap: wrap; gap: 5px; }',
    '  .pill { background: #fff; border: 1px solid #d8e9de; border-radius: 999px; padding: 2px 8px; font-size: 11px; color: #10201a; font-weight: 600; }',
    '  .card-actions { margin-top: 10px; display: flex; justify-content: flex-end; gap: 6px; flex-wrap: wrap; }',
    '  .empty { text-align: center; padding: 48px 16px; color: #50635a; }',
    '  .empty-title { font-size: 15px; font-weight: 700; color: #10201a; margin-bottom: 6px; }',
    '  .error { display: none; margin-top: 10px; padding: 8px 10px; border-radius: 8px; background: #fce9ea; color: #b91f2b; font-size: 12px; }',
    '  .footer { margin-top: 12px; display: flex; justify-content: flex-end; }',
    '</style></head><body>',
    '  <div class="topbar">',
    '    <div class="count" id="countLabel">Loading messages...</div>',
    '    <div class="bar-actions">',
    '      <button type="button" class="btn-soft" id="cleanPastBtn" style="display:none" onclick="handleClearPast()">Clean past</button>',
    '      <button type="button" class="btn-danger-soft" id="resetAllBtn" style="display:none" onclick="handleResetAll()">Reset all</button>',
    '      <button type="button" class="btn-primary" id="newBtn" onclick="openNew()">+ New</button>',
    '    </div>',
    '  </div>',
    '  <div class="error" id="errBox"></div>',
    '  <div class="list" id="list"></div>',
    '  <div class="footer"><button type="button" class="btn-soft" onclick="google.script.host.close()">Close</button></div>',
    '<script>',
    '  var items = [];',
    '  var busy = false;',
    '  var confirmDeleteRow = null;',
    '  var confirmResetAll = false;',
    '  function showErr(msg) {',
    '    var box = document.getElementById("errBox");',
    '    box.textContent = msg;',
    '    box.style.display = "block";',
    '  }',
    '  function clearErr() {',
    '    document.getElementById("errBox").style.display = "none";',
    '  }',
    '  function setBusy(state) {',
    '    busy = state;',
    '    document.querySelectorAll("button").forEach(function (b) { b.disabled = state; });',
    '  }',
    '  function scheduleLabel(item) {',
    '    if (item.days) return item.days;',
    '    if (item.startDate && item.endDate && item.endDate !== item.startDate) return item.startDate + " to " + item.endDate;',
    '    if (item.startDate) return item.startDate;',
    '    return "No date set";',
    '  }',
    '  function makePill(text) {',
    '    var s = document.createElement("span");',
    '    s.className = "pill";',
    '    s.textContent = text;',
    '    return s;',
    '  }',
    '  function render() {',
    '    var list = document.getElementById("list");',
    '    list.textContent = "";',
    '    var expiredCount = items.filter(function (x) { return x.isPast; }).length;',
    '    document.getElementById("countLabel").textContent = items.length === 1 ? "1 scheduled message" : (items.length + " scheduled messages");',
    '    var cleanBtn = document.getElementById("cleanPastBtn");',
    '    cleanBtn.style.display = expiredCount > 0 ? "inline-block" : "none";',
    '    cleanBtn.textContent = "Clean past (" + expiredCount + ")";',
    '    var resetBtn = document.getElementById("resetAllBtn");',
    '    resetBtn.style.display = items.length > 0 ? "inline-block" : "none";',
    '    resetBtn.className = confirmResetAll ? "btn-danger" : "btn-danger-soft";',
    '    resetBtn.textContent = confirmResetAll ? "Confirm reset all" : "Reset all";',
    '    if (items.length === 0) {',
    '      var empty = document.createElement("div");',
    '      empty.className = "empty";',
    '      var et = document.createElement("div");',
    '      et.className = "empty-title";',
    '      et.textContent = "No scheduled messages";',
    '      var es = document.createElement("div");',
    '      es.textContent = "Create one to send a notification or show a Home Today card.";',
    '      var eb = document.createElement("button");',
    '      eb.type = "button";',
    '      eb.className = "btn-primary";',
    '      eb.style.marginTop = "14px";',
    '      eb.textContent = "+ New Scheduled Message";',
    '      eb.onclick = openNew;',
    '      empty.appendChild(et);',
    '      empty.appendChild(es);',
    '      empty.appendChild(eb);',
    '      list.appendChild(empty);',
    '      return;',
    '    }',
    '    items.forEach(function (item) {',
    '      var card = document.createElement("div");',
    '      card.className = "card" + (item.active ? "" : " paused");',
    '      var head = document.createElement("div");',
    '      head.className = "card-head";',
    '      var titleEl = document.createElement("div");',
    '      titleEl.className = "title";',
    '      titleEl.textContent = item.title;',
    '      var badge = document.createElement("span");',
    '      if (item.isPast) { badge.className = "badge b-expired"; badge.textContent = "Expired"; }',
    '      else if (item.active) { badge.className = "badge b-active"; badge.textContent = "Active"; }',
    '      else { badge.className = "badge b-paused"; badge.textContent = "Paused"; }',
    '      head.appendChild(titleEl);',
    '      head.appendChild(badge);',
    '      card.appendChild(head);',
    '      if (item.message) {',
    '        var msgEl = document.createElement("div");',
    '        msgEl.className = "msg";',
    '        msgEl.textContent = item.message;',
    '        card.appendChild(msgEl);',
    '      }',
    '      var meta = document.createElement("div");',
    '      meta.className = "meta";',
    '      meta.appendChild(makePill(scheduleLabel(item)));',
    '      if (item.time) meta.appendChild(makePill(item.time));',
    '      meta.appendChild(makePill(item.delivery));',
    '      meta.appendChild(makePill(item.department && item.department !== "All" ? item.department : "All depts"));',
    '      if (item.style && item.style !== "Normal") meta.appendChild(makePill(item.style));',
    '      if (item.openScreen && item.openScreen !== "None") meta.appendChild(makePill("Opens " + item.openScreen));',
    '      meta.appendChild(makePill("Row " + item.row));',
    '      card.appendChild(meta);',
    '      var actions = document.createElement("div");',
    '      actions.className = "card-actions";',
    '      var toggleBtn = document.createElement("button");',
    '      toggleBtn.type = "button";',
    '      toggleBtn.className = "btn-soft";',
    '      toggleBtn.textContent = item.active ? "Pause" : "Resume";',
    '      toggleBtn.onclick = function () { doToggle(item.row, !item.active); };',
    '      var delBtn = document.createElement("button");',
    '      delBtn.type = "button";',
    '      var confirming = confirmDeleteRow === item.row;',
    '      delBtn.className = confirming ? "btn-danger" : "btn-danger-soft";',
    '      delBtn.textContent = confirming ? "Confirm delete" : "Delete";',
    '      delBtn.onclick = function () { doDelete(item.row); };',
    '      actions.appendChild(toggleBtn);',
    '      actions.appendChild(delBtn);',
    '      card.appendChild(actions);',
    '      list.appendChild(card);',
    '    });',
    '  }',
    '  function onData(next) {',
    '    items = Array.isArray(next) ? next : [];',
    '    confirmDeleteRow = null;',
    '    confirmResetAll = false;',
    '    setBusy(false);',
    '    render();',
    '  }',
    '  function onFail(err) {',
    '    setBusy(false);',
    '    showErr(err && err.message ? err.message : String(err));',
    '    render();',
    '  }',
    '  function load() {',
    '    clearErr();',
    '    setBusy(true);',
    '    google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).listScheduledMessages();',
    '  }',
    '  function doToggle(row, nextActive) {',
    '    if (busy) return;',
    '    clearErr();',
    '    confirmDeleteRow = null;',
    '    confirmResetAll = false;',
    '    setBusy(true);',
    '    google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).toggleScheduledMessageActive(row, nextActive);',
    '  }',
    '  function doDelete(row) {',
    '    if (busy) return;',
    '    clearErr();',
    '    confirmResetAll = false;',
    '    if (confirmDeleteRow !== row) {',
    '      confirmDeleteRow = row;',
    '      render();',
    '      return;',
    '    }',
    '    setBusy(true);',
    '    google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).deleteScheduledMessage(row);',
    '  }',
    '  function handleClearPast() {',
    '    if (busy) return;',
    '    clearErr();',
    '    confirmDeleteRow = null;',
    '    confirmResetAll = false;',
    '    setBusy(true);',
    '    google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).clearScheduledMessages("expired");',
    '  }',
    '  function handleResetAll() {',
    '    if (busy) return;',
    '    clearErr();',
    '    confirmDeleteRow = null;',
    '    if (!confirmResetAll) {',
    '      confirmResetAll = true;',
    '      render();',
    '      return;',
    '    }',
    '    setBusy(true);',
    '    google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).clearScheduledMessages("all");',
    '  }',
    '  function openNew() {',
    '    if (busy) return;',
    '    setBusy(true);',
    '    google.script.run.withFailureHandler(onFail).openNewMessageDialog();',
    '  }',
    '  load();',
    '</script></body></html>',
  ].join('\n');
}

function cleanTimeDisplay_(rawVal, displayVal) {
  var isTimeSerial =
    (rawVal instanceof Date && !isNaN(rawVal.getTime())) ||
    (typeof rawVal === 'number' && isFinite(rawVal) && rawVal >= 0 && rawVal < 1);
  var disp = String(displayVal || '').trim();
  if (isTimeSerial) {
    return disp.replace(/^(\d{1,2}:\d{2}):\d{2}(\s*[AP]M)?$/i, '$1$2').trim();
  }
  return disp;
}

function listHolidayNames_() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var names = [];
  var seen = {};
  var holidaysSheet = ss.getSheetByName('Holidays');
  if (holidaysSheet && holidaysSheet.getLastRow() >= 2) {
    var vals = holidaysSheet.getRange(2, 2, holidaysSheet.getLastRow() - 1, 1).getDisplayValues();
    for (var i = 0; i < vals.length; i++) {
      var raw = String(vals[i][0] || '').split(' (')[0].trim();
      var lower = raw.toLowerCase();
      if (raw && !seen[lower]) {
        seen[lower] = true;
        names.push(raw);
      }
    }
  }
  var messagesSheet = ss.getSheetByName('Messages');
  if (messagesSheet && messagesSheet.getLastRow() >= 2) {
    var cols = Math.max(2, Math.min(8, messagesSheet.getLastColumn ? messagesSheet.getLastColumn() : 8));
    var h = messagesSheet.getRange(1, 1, 1, cols).getDisplayValues()[0]
      .map(function (v) { return String(v || '').trim().toLowerCase(); });
    var catCol = h[0] === 'active' ? 2 : 1;
    var catVals = messagesSheet.getRange(2, catCol, messagesSheet.getLastRow() - 1, 1).getDisplayValues();
    for (var j = 0; j < catVals.length; j++) {
      var c = String(catVals[j][0] || '').trim();
      var cLower = c.toLowerCase();
      if (c && cLower !== 'other holiday' && !isNonHolidayCategory_(c) && !seen[cLower]) {
        seen[cLower] = true;
        names.push(c);
      }
    }
  }
  if (!seen['other holiday']) {
    names.push('Other holiday');
  }
  return names;
}

function readExistingEvergreenEntries_(sheet) {
  var lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];
  var maxCols = Math.max(3, Math.min(8, sheet.getMaxColumns ? sheet.getMaxColumns() : 8));
  var headers = sheet.getRange(1, 1, 1, maxCols).getDisplayValues()[0]
    .map(function (v) { return String(v || '').trim().toLowerCase().replace(/\s+/g, ' '); });

  var isOrganized =
    headers.length >= 4 &&
    headers[0] === 'active' &&
    (headers[1] === 'category' || headers[1] === 'occasion') &&
    headers[2] === 'title' &&
    headers[3] === 'message';

  var isLegacy =
    headers[0] === 'occasion' &&
    headers[1] === 'title' &&
    headers[2] === 'message';

  if (!isOrganized && !isLegacy) {
    throw new Error(
      'Messages tab headers do not match either "Occasion | Title | Message" or ' +
      '"Active | Category | Title | Message | Time | Delivery | Style | Open". No changes were made.'
    );
  }

  var readCols = isOrganized ? 8 : 3;
  var range = sheet.getRange(2, 1, lastRow - 1, readCols);
  var rawRows = range.getValues();
  var dispRows = range.getDisplayValues();
  var entries = [];

  for (var i = 0; i < rawRows.length; i++) {
    var raw = rawRows[i];
    var disp = dispRows[i];
    if (isLegacy) {
      var lCat = String(disp[0] || '').trim();
      var lTitle = String(disp[1] || '').trim();
      var lMsg = String(disp[2] || '').trim();
      if (!lCat && !lTitle && !lMsg) continue;
      entries.push({
        active: true,
        category: lCat,
        title: lTitle,
        message: lMsg,
        time: '',
        delivery: '',
        style: '',
        open: '',
      });
    } else {
      var restBlank = true;
      for (var c = 1; c < 8; c++) {
        if (String(disp[c] || '').trim() !== '') {
          restBlank = false;
          break;
        }
      }
      if (restBlank) continue;
      var active = raw[0] === true || ['true', 'yes', '1', 'on', 'checked'].indexOf(String(disp[0] || '').trim().toLowerCase()) >= 0;
      entries.push({
        active: active,
        category: String(disp[1] || '').trim(),
        title: String(disp[2] || '').trim(),
        message: String(disp[3] || '').trim(),
        time: cleanTimeDisplay_(raw[4], disp[4]),
        delivery: String(disp[5] || '').trim(),
        style: String(disp[6] || '').trim(),
        open: String(disp[7] || '').trim(),
      });
    }
  }
  return entries;
}

function readExistingRuleMap_(sheet) {
  var map = {};
  if (!sheet || sheet.getLastRow() < 2) return map;
  var headers = sheet.getRange(1, 1, 1, 8).getDisplayValues()[0]
    .map(function (v) { return String(v || '').trim().toLowerCase().replace(/\s+/g, ' '); });
  if (headers[0] !== 'active' || headers[1] !== 'category' || headers[2] !== 'when') {
    return map;
  }
  var range = sheet.getRange(2, 1, sheet.getLastRow() - 1, 8);
  var rawRows = range.getValues();
  var dispRows = range.getDisplayValues();
  for (var i = 0; i < rawRows.length; i++) {
    var raw = rawRows[i];
    var disp = dispRows[i];
    var cat = String(disp[1] || '').trim();
    if (!cat) continue;
    var active = raw[0] === true || ['true', 'yes', '1', 'on', 'checked'].indexOf(String(disp[0] || '').trim().toLowerCase()) >= 0;
    map[cat.toLowerCase()] = {
      active: active,
      when: String(disp[2] || '').trim(),
      time: cleanTimeDisplay_(raw[3], disp[3]),
      delivery: String(disp[4] || '').trim(),
      style: String(disp[5] || '').trim(),
      open: String(disp[6] || '').trim(),
      notes: String(disp[7] || '').trim(),
    };
  }
  return map;
}

function applySafeBorder_(range, color) {
  if (range && typeof range.setBorder === 'function') {
    var style = SpreadsheetApp.BorderStyle ? SpreadsheetApp.BorderStyle.SOLID : null;
    range.setBorder(true, true, true, true, true, true, color || '#D8E9DE', style);
  }
}

function clearSafeBorder_(range) {
  if (range && typeof range.setBorder === 'function') {
    range.setBorder(false, false, false, false, false, false);
  }
}

function setupMessageRulesTab_(ss, existingRulesMap) {
  var sheet = ss.getSheetByName('Message Rules');
  if (!sheet) {
    sheet = ss.insertSheet('Message Rules');
  }
  var savedMap = existingRulesMap || readExistingRuleMap_(sheet);
  var clearRows = Math.max(sheet.getMaxRows(), 20);
  if (sheet.getFilter && sheet.getFilter()) sheet.getFilter().remove();
  var resetRange = sheet.getRange(1, 1, clearRows, 8);
  if (resetRange.breakApart) resetRange.breakApart();
  resetRange.clearDataValidations();
  resetRange.clearContent();
  resetRange.setBackground('#FFFFFF');
  clearSafeBorder_(resetRange);

  var headerRange = sheet.getRange(1, 1, 1, 8);
  headerRange.setValues([MESSAGE_RULES_HEADERS]);
  headerRange
    .setBackground('#0F7039')
    .setFontColor('#FFFFFF')
    .setFontWeight('bold')
    .setFontSize(10)
    .setHorizontalAlignment('left')
    .setVerticalAlignment('middle');
  sheet.setRowHeight(1, 34);
  sheet.setFrozenRows(1);

  var widths = [68, 140, 145, 110, 125, 115, 120, 390];
  for (var w = 0; w < widths.length; w++) {
    sheet.setColumnWidth(w + 1, widths[w]);
  }

  var rows = [];
  var bgs = [];
  var fgs = [];
  var weights = [];
  for (var i = 0; i < CATEGORY_SECTIONS.length; i++) {
    var sec = CATEGORY_SECTIONS[i];
    var prev = savedMap[sec.key.toLowerCase()];
    var def = sec.defaultRule;
    rows.push([
      prev ? prev.active : def.active,
      sec.key,
      prev && prev.when ? prev.when : def.when,
      prev ? prev.time : def.time,
      prev && prev.delivery ? prev.delivery : def.delivery,
      prev && prev.style ? prev.style : def.style,
      prev && prev.open ? prev.open : def.open,
      prev && prev.notes ? prev.notes : def.notes,
    ]);
    bgs.push([sec.pillBg, sec.bannerBg, '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FBFDFC']);
    fgs.push([sec.bannerFg, sec.bannerFg, '#10201A', '#10201A', '#10201A', '#10201A', '#10201A', '#50635A']);
    weights.push(['normal', 'bold', 'normal', 'normal', 'normal', 'normal', 'normal', 'normal']);
  }

  var dataRange = sheet.getRange(2, 1, CATEGORY_SECTIONS.length, 8);
  sheet.getRange(2, 4, CATEGORY_SECTIONS.length, 1).setNumberFormat('@');
  sheet.getRange(2, 1, CATEGORY_SECTIONS.length, 1).insertCheckboxes();
  dataRange.setValues(rows);
  dataRange.setBackgrounds(bgs);
  dataRange.setFontColors(fgs);
  dataRange.setFontWeights(weights);
  dataRange.setVerticalAlignment('middle');
  dataRange.setWrap(true);
  applySafeBorder_(dataRange, '#CFE0D5');

  for (var r = 0; r < CATEGORY_SECTIONS.length; r++) {
    sheet.setRowHeight(r + 2, 42);
    sheet.getRange(r + 2, 3).setDataValidation(
      SpreadsheetApp.newDataValidation()
        .requireValueInList(CATEGORY_SECTIONS[r].whenOptions, true)
        .setAllowInvalid(CATEGORY_SECTIONS[r].key !== 'Holidays')
        .build()
    );
  }

  sheet.getRange(2, 4, CATEGORY_SECTIONS.length, 1).setDataValidation(
    buildTimeValidation_(2, 'D')
  );
  sheet.getRange(2, 5, CATEGORY_SECTIONS.length, 1).setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(DELIVERY_OPTIONS, true).setAllowInvalid(false).build()
  );
  sheet.getRange(2, 6, CATEGORY_SECTIONS.length, 1).setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(STYLE_OPTIONS, true).setAllowInvalid(false).build()
  );
  sheet.getRange(2, 7, CATEGORY_SECTIONS.length, 1).setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(OPEN_OPTIONS, true).setAllowInvalid(false).build()
  );

  if (sheet.getRange(1, 4).setNote) {
    sheet.getRange(1, 4).setNote('Dhaka time (e.g. 8:30 PM or 20:30). Leave blank for After class / All day.');
    sheet.getRange(1, 5).setNote('Where this category appears: Notification, Home Card, or Both.');
    sheet.getRange(1, 7).setNote('Screen to open when students tap the card or notification.');
  }

  if (sheet.setTabColor) sheet.setTabColor('#0B6E75');
  if (sheet.setHiddenGridlines) sheet.setHiddenGridlines(true);
  return sheet;
}

function groupEntriesBySection_(entries) {
  var buckets = {};
  for (var i = 0; i < CATEGORY_SECTIONS.length; i++) {
    buckets[CATEGORY_SECTIONS[i].key] = [];
  }
  for (var j = 0; j < entries.length; j++) {
    var entry = entries[j];
    var sec = getSectionByKey_(entry.category);
    buckets[sec.key].push(entry);
  }
  var hols = buckets.Holidays;
  if (hols.length > 1) {
    var order = [];
    var byName = {};
    var others = [];
    for (var k = 0; k < hols.length; k++) {
      var h = hols[k];
      var lower = String(h.category || '').trim().toLowerCase();
      if (lower === 'other holiday') {
        others.push(h);
      } else {
        if (!byName[lower]) {
          byName[lower] = [];
          order.push(lower);
        }
        byName[lower].push(h);
      }
    }
    var sorted = [];
    for (var m = 0; m < order.length; m++) {
      sorted = sorted.concat(byName[order[m]]);
    }
    buckets.Holidays = sorted.concat(others);
  }
  return buckets;
}

function styleEvergreenSectionRows_(sheet, startRow, numRows, sec, holidayNames, preserveCheckboxValues) {
  if (numRows <= 0) return;
  var cbRange = sheet.getRange(startRow, 1, numRows, 1);
  if (preserveCheckboxValues) {
    cbRange.setDataValidation(SpreadsheetApp.newDataValidation().requireCheckbox().build());
  } else {
    cbRange.insertCheckboxes();
  }
  sheet.getRange(startRow, 5, numRows, 1).setNumberFormat('@');
  sheet.getRange(startRow, 5, numRows, 1).setDataValidation(buildTimeValidation_(startRow, 'E'));
  sheet.getRange(startRow, 6, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(DELIVERY_OPTIONS, true).setAllowInvalid(false).build()
  );
  sheet.getRange(startRow, 7, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(STYLE_OPTIONS, true).setAllowInvalid(false).build()
  );
  sheet.getRange(startRow, 8, numRows, 1).setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(OPEN_OPTIONS, true).setAllowInvalid(false).build()
  );
  if (sec.key === 'Holidays' && holidayNames && holidayNames.length > 0) {
    sheet.getRange(startRow, 2, numRows, 1).setDataValidation(
      SpreadsheetApp.newDataValidation()
        .requireValueInList(holidayNames, true)
        .setAllowInvalid(true)
        .setHelpText('Pick a holiday name from the Holidays tab (or type a custom name).')
        .build()
    );
  } else {
    sheet.getRange(startRow, 2, numRows, 1).setDataValidation(
      SpreadsheetApp.newDataValidation()
        .requireValueInList([sec.key], true)
        .setAllowInvalid(true)
        .build()
    );
  }
}

function restoreAllEvergreenActive() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet || sheet.getLastRow() < 2) return { updated: 0 };
  var rowCount = sheet.getLastRow() - 1;
  var range = sheet.getRange(2, 1, rowCount, 8);
  var rawRows = range.getValues();
  var dispRows = range.getDisplayValues();
  var activeCol = [];
  var updated = 0;

  for (var i = 0; i < rawRows.length; i++) {
    var restBlank = true;
    for (var c = 1; c < 8; c++) {
      if (String(dispRows[i][c] || '').trim() !== '') {
        restBlank = false;
        break;
      }
    }
    if (restBlank) {
      activeCol.push([rawRows[i][0]]);
    } else {
      if (rawRows[i][0] !== true) updated += 1;
      activeCol.push([true]);
    }
  }
  sheet.getRange(2, 1, rowCount, 1).setValues(activeCol);
  if (SpreadsheetApp.flush) SpreadsheetApp.flush();
  ss.toast('Enabled ' + updated + ' evergreen message(s) on Messages.', 'Amraust', 4);
  return { updated: updated };
}

function organizeMessagesTabs() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var messagesSheet = ss.getSheetByName('Messages');
  if (!messagesSheet) {
    throw new Error('Messages sheet not found.');
  }

  var existingEntries = readExistingEvergreenEntries_(messagesSheet);
  var buckets = groupEntriesBySection_(existingEntries);
  var holidayNames = listHolidayNames_();

  var existingRulesSheet = ss.getSheetByName('Message Rules');
  var existingRulesMap = readExistingRuleMap_(existingRulesSheet);
  var rulesSheet = setupMessageRulesTab_(ss, existingRulesMap);

  var scheduledSheet = ss.getSheetByName('Scheduled');
  if (scheduledSheet && scheduledSheet.setTabColor) {
    scheduledSheet.setTabColor('#0F7039');
  }

  var allValues = [];
  var allBgs = [];
  var allFgs = [];
  var allWeights = [];
  var allSizes = [];
  var allAligns = [];
  var sectionMeta = [];
  var rowHeights = [];
  var cursor = 2;

  for (var s = 0; s < CATEGORY_SECTIONS.length; s++) {
    var sec = CATEGORY_SECTIONS[s];
    var list = buckets[sec.key];
    var bannerRow = cursor;
    allValues.push([sec.banner, '', '', '', '', '', '', '']);
    allBgs.push([sec.bannerBg, sec.bannerBg, sec.bannerBg, sec.bannerBg, sec.bannerBg, sec.bannerBg, sec.bannerBg, sec.bannerBg]);
    allFgs.push([sec.bannerFg, sec.bannerFg, sec.bannerFg, sec.bannerFg, sec.bannerFg, sec.bannerFg, sec.bannerFg, sec.bannerFg]);
    allWeights.push(['bold', 'bold', 'bold', 'bold', 'bold', 'bold', 'bold', 'bold']);
    allSizes.push([10, 10, 10, 10, 10, 10, 10, 10]);
    allAligns.push(['left', 'left', 'left', 'left', 'left', 'left', 'left', 'left']);
    rowHeights.push(30);
    cursor += 1;

    var dataStart = cursor;
    for (var i = 0; i < list.length; i++) {
      var item = list[i];
      var rowBg = i % 2 === 1 ? sec.rowAltBg : '#FFFFFF';
      allValues.push([
        item.active,
        item.category,
        item.title,
        item.message,
        item.time,
        item.delivery,
        item.style,
        item.open,
      ]);
      allBgs.push([rowBg, sec.pillBg, rowBg, rowBg, rowBg, rowBg, rowBg, rowBg]);
      allFgs.push(['#10201A', sec.bannerFg, '#10201A', '#24352E', '#10201A', '#10201A', '#10201A', '#10201A']);
      allWeights.push(['normal', 'bold', 'bold', 'normal', 'normal', 'normal', 'normal', 'normal']);
      allSizes.push([10, 9, 10, 10, 9, 9, 9, 9]);
      allAligns.push(['center', 'left', 'left', 'left', 'left', 'left', 'left', 'left']);
      var estLines = item.message.length > 130 ? 3 : (item.message.length > 68 || item.title.length > 26 ? 2 : 1);
      rowHeights.push(estLines === 3 ? 56 : estLines === 2 ? 42 : 30);
      cursor += 1;
    }

    for (var b = 0; b < BLANK_ROWS_PER_SECTION; b++) {
      allValues.push([false, '', '', '', '', '', '', '']);
      allBgs.push(['#FCFEFD', '#FCFEFD', '#FCFEFD', '#FCFEFD', '#FCFEFD', '#FCFEFD', '#FCFEFD', '#FCFEFD']);
      allFgs.push(['#50635A', '#50635A', '#10201A', '#24352E', '#50635A', '#50635A', '#50635A', '#50635A']);
      allWeights.push(['normal', 'normal', 'normal', 'normal', 'normal', 'normal', 'normal', 'normal']);
      allSizes.push([10, 9, 10, 10, 9, 9, 9, 9]);
      allAligns.push(['center', 'left', 'left', 'left', 'left', 'left', 'left', 'left']);
      rowHeights.push(28);
      cursor += 1;
    }

    sectionMeta.push({
      sec: sec,
      bannerRow: bannerRow,
      dataStart: dataStart,
      dataCount: list.length + BLANK_ROWS_PER_SECTION,
    });

    if (s < CATEGORY_SECTIONS.length - 1) {
      allValues.push(['', '', '', '', '', '', '', '']);
      allBgs.push(['#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF']);
      allFgs.push(['#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF']);
      allWeights.push(['normal', 'normal', 'normal', 'normal', 'normal', 'normal', 'normal', 'normal']);
      allSizes.push([9, 9, 9, 9, 9, 9, 9, 9]);
      allAligns.push(['left', 'left', 'left', 'left', 'left', 'left', 'left', 'left']);
      rowHeights.push(14);
      cursor += 1;
    }
  }

  var totalDataRows = allValues.length;
  var neededLastRow = totalDataRows + 1;
  var currentMaxRows = messagesSheet.getMaxRows();
  if (neededLastRow > currentMaxRows && messagesSheet.insertRowsAfter) {
    messagesSheet.insertRowsAfter(currentMaxRows, neededLastRow - currentMaxRows);
  }
  var clearRows = Math.max(neededLastRow, messagesSheet.getLastRow(), currentMaxRows);
  var clearCols = Math.max(8, messagesSheet.getMaxColumns ? messagesSheet.getMaxColumns() : 8);

  if (messagesSheet.getFilter && messagesSheet.getFilter()) {
    messagesSheet.getFilter().remove();
  }
  var fullRange = messagesSheet.getRange(1, 1, clearRows, clearCols);
  if (fullRange.breakApart) fullRange.breakApart();
  fullRange.clearDataValidations();
  fullRange.clearContent();
  fullRange.setBackground('#FFFFFF');
  clearSafeBorder_(fullRange);

  var headerRange = messagesSheet.getRange(1, 1, 1, 8);
  headerRange.setValues([ORGANIZED_MESSAGES_HEADERS]);
  headerRange.setBackgrounds([[
    '#0F7039', '#0F7039', '#0F7039', '#0F7039',
    '#185A37', '#185A37', '#185A37', '#185A37',
  ]]);
  headerRange
    .setFontColor('#FFFFFF')
    .setFontWeight('bold')
    .setFontSize(10)
    .setHorizontalAlignment('left')
    .setVerticalAlignment('middle');
  messagesSheet.setRowHeight(1, 34);
  messagesSheet.setFrozenRows(1);

  if (messagesSheet.getRange(1, 5).setNote) {
    messagesSheet.getRange(1, 5).setNote('Optional override — leave blank to use Message Rules. Example: 8:30 PM, 20:30, or All day.');
    messagesSheet.getRange(1, 6).setNote('Optional override — leave blank to use Message Rules.');
    messagesSheet.getRange(1, 7).setNote('Optional override — leave blank to use Message Rules.');
    messagesSheet.getRange(1, 8).setNote('Optional override — leave blank to use Message Rules.');
  }

  var widths = [68, 220, 220, 440, 100, 118, 110, 120];
  for (var w = 0; w < widths.length; w++) {
    messagesSheet.setColumnWidth(w + 1, widths[w]);
  }

  // Insert checkboxes BEFORE writing values so Google Sheets never resets TRUE to FALSE.
  for (var m0 = 0; m0 < sectionMeta.length; m0++) {
    var meta0 = sectionMeta[m0];
    messagesSheet.getRange(meta0.dataStart, 1, meta0.dataCount, 1).insertCheckboxes();
  }

  var bodyRange = messagesSheet.getRange(2, 1, totalDataRows, 8);
  messagesSheet.getRange(2, 5, totalDataRows, 1).setNumberFormat('@');
  bodyRange.setValues(allValues);
  bodyRange.setBackgrounds(allBgs);
  bodyRange.setFontColors(allFgs);
  bodyRange.setFontWeights(allWeights);
  bodyRange.setFontSizes(allSizes);
  bodyRange.setHorizontalAlignments(allAligns);
  bodyRange.setVerticalAlignment('middle');
  bodyRange.setWrap(true);

  for (var rh = 0; rh < rowHeights.length; rh++) {
    messagesSheet.setRowHeight(rh + 2, rowHeights[rh]);
  }

  for (var m = 0; m < sectionMeta.length; m++) {
    var meta = sectionMeta[m];
    var bannerRange = messagesSheet.getRange(meta.bannerRow, 1, 1, 8);
    if (bannerRange.merge) bannerRange.merge();
    applySafeBorder_(bannerRange, '#C6DDD0');
    var rowsRange = messagesSheet.getRange(meta.dataStart, 1, meta.dataCount, 8);
    applySafeBorder_(rowsRange, '#DCEBE2');
    styleEvergreenSectionRows_(messagesSheet, meta.dataStart, meta.dataCount, meta.sec, holidayNames, true);
  }

  if (SpreadsheetApp.flush) SpreadsheetApp.flush();

  if (messagesSheet.setTabColor) messagesSheet.setTabColor('#1F7A4C');
  if (messagesSheet.setHiddenGridlines) messagesSheet.setHiddenGridlines(true);

  if (scheduledSheet && ss.setActiveSheet && ss.moveActiveSheet && scheduledSheet.getIndex && rulesSheet.getIndex) {
    try {
      var targetPos = scheduledSheet.getIndex() + 1;
      if (rulesSheet.getIndex() !== targetPos) {
        ss.setActiveSheet(rulesSheet);
        ss.moveActiveSheet(targetPos);
      }
      ss.setActiveSheet(messagesSheet);
    } catch (e) {}
  }

  ss.toast(
    'Organized ' + existingEntries.length + ' message(s) across ' + CATEGORY_SECTIONS.length + ' categories + Message Rules!',
    'Amraust',
    6
  );
  return { count: existingEntries.length, categories: CATEGORY_SECTIONS.length, lastRow: neededLastRow };
}

function findEvergreenSectionBounds_(sheet, sectionKey) {
  var lastRow = Math.max(sheet.getLastRow(), 2);
  var colA = sheet.getRange(2, 1, lastRow - 1, 1).getDisplayValues();
  var targetUpper = sectionKey.toUpperCase();
  var bannerRow = -1;
  var nextBannerRow = lastRow + 1;

  for (var i = 0; i < colA.length; i++) {
    var txt = String(colA[i][0] || '').trim();
    if (txt.indexOf('▪ ') === 0) {
      var label = txt.substring(2).split(' — ')[0].trim().toUpperCase();
      var rowNum = i + 2;
      if (bannerRow === -1 && label === targetUpper) {
        bannerRow = rowNum;
      } else if (bannerRow !== -1) {
        nextBannerRow = rowNum;
        break;
      }
    }
  }
  if (bannerRow === -1) return null;
  var endRow = nextBannerRow <= lastRow ? nextBannerRow - 2 : lastRow;
  if (endRow < bannerRow + 1) endRow = bannerRow;
  return { bannerRow: bannerRow, startRow: bannerRow + 1, endRow: endRow };
}

function validateEvergreenPayload_(payload) {
  if (!payload || typeof payload !== 'object') {
    throw new Error('Invalid message submission.');
  }
  var category = String(payload.category || '').trim();
  var title = String(payload.title || '').trim();
  var message = String(payload.message || '').trim();
  if (!category || category.length > 160) throw new Error('Category is required (max 160 characters).');
  if (!title || title.length > 100) throw new Error('Title must be 1 to 100 characters.');
  if (!message || message.length > 300) throw new Error('Message must be 1 to 300 characters.');
  if (category.charAt(0) === '=' || title.charAt(0) === '=' || message.charAt(0) === '=') {
    throw new Error('Formulas starting with "=" are not allowed.');
  }

  var time = String(payload.time || '').trim();
  if (time) {
    if (time.charAt(0) === '=') throw new Error('Formulas are not allowed in Time.');
    var tLower = time.toLowerCase().replace(/\s+/g, ' ');
    if (tLower === 'all day' || tLower === 'all-day' || tLower === 'anytime') {
      time = 'All day';
    } else if (/^\d{1,2}:\d{2}$/.test(time)) {
      time = formatTime12h_(time);
    } else if (!/^(0?[1-9]|1[0-2])(:[0-5][0-9])?\s*(am|pm)$/i.test(time)) {
      throw new Error('Enter a valid time (e.g. 8:30 PM, 20:30, or All day).');
    }
  }

  var delivery = String(payload.delivery || '').trim();
  if (delivery && DELIVERY_OPTIONS.indexOf(delivery) < 0) {
    throw new Error('Invalid Delivery option.');
  }
  var style = String(payload.style || '').trim();
  if (style && STYLE_OPTIONS.indexOf(style) < 0) {
    throw new Error('Invalid Style option.');
  }
  var openScreen = String(payload.openScreen || '').trim();
  if (openScreen && OPEN_OPTIONS.indexOf(openScreen) < 0) {
    throw new Error('Invalid Open screen option.');
  }

  return {
    active: payload.active === undefined ? true : Boolean(payload.active),
    category: category,
    title: title,
    message: message,
    time: time,
    delivery: delivery,
    style: style,
    openScreen: openScreen,
  };
}

function writeEvergreenRow_(sheet, row, entry, sec, holidayNames) {
  sheet.getRange(row, 5).setNumberFormat('@');
  styleEvergreenSectionRows_(sheet, row, 1, sec, holidayNames, true);
  sheet.getRange(row, 1).insertCheckboxes().setValue(entry.active);
  sheet.getRange(row, 2, 1, 7).setValues([[
    entry.category,
    entry.title,
    entry.message,
    entry.time,
    entry.delivery,
    entry.style,
    entry.openScreen,
  ]]);
  sheet.getRange(row, 1, 1, 8).setBackgrounds([[
    '#FFFFFF', sec.pillBg, '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF',
  ]]);
  sheet.getRange(row, 1, 1, 8).setFontColors([[
    '#10201A', sec.bannerFg, '#10201A', '#24352E', '#10201A', '#10201A', '#10201A', '#10201A',
  ]]);
  sheet.getRange(row, 1, 1, 8).setFontWeights([[
    'normal', 'bold', 'bold', 'normal', 'normal', 'normal', 'normal', 'normal',
  ]]);
  sheet.getRange(row, 1, 1, 8).setVerticalAlignment('middle').setWrap(true);
  applySafeBorder_(sheet.getRange(row, 1, 1, 8), '#DCEBE2');
  var estLines = entry.message.length > 130 ? 3 : (entry.message.length > 68 || entry.title.length > 26 ? 2 : 1);
  sheet.setRowHeight(row, estLines === 3 ? 56 : estLines === 2 ? 42 : 30);
}

function saveEvergreenMessage(payload) {
  var entry = validateEvergreenPayload_(payload);
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet) throw new Error('Messages sheet not found.');
  var sec = getSectionByKey_(entry.category);
  var bounds = findEvergreenSectionBounds_(sheet, sec.key);
  if (!bounds) {
    organizeMessagesTabs();
    bounds = findEvergreenSectionBounds_(sheet, sec.key);
  }
  var holidayNames = sec.key === 'Holidays' ? listHolidayNames_() : null;
  var targetRow = -1;
  if (bounds.endRow >= bounds.startRow) {
    var existing = sheet.getRange(bounds.startRow, 2, bounds.endRow - bounds.startRow + 1, 7).getDisplayValues();
    for (var i = 0; i < existing.length; i++) {
      var blank = existing[i].every(function (v) { return String(v || '').trim() === ''; });
      if (blank) {
        targetRow = bounds.startRow + i;
        break;
      }
    }
  }
  if (targetRow === -1) {
    targetRow = bounds.endRow + 1;
    sheet.insertRowBefore(targetRow);
  }
  writeEvergreenRow_(sheet, targetRow, entry, sec, holidayNames);
  ss.toast('Added "' + entry.title + '" to ' + sec.key + '.', 'Amraust', 4);
  return { row: targetRow, section: sec.key };
}

function dhakaTodayParts_() {
  var iso = Utilities.formatDate(new Date(), 'Asia/Dhaka', 'yyyy-MM-dd');
  var p = iso.split('-').map(Number);
  var dayNum = Math.floor(Date.UTC(p[0], p[1] - 1, p[2]) / 86400000);
  var jsDow = new Date(Date.UTC(p[0], p[1] - 1, p[2])).getUTCDay();
  var isoDow = jsDow === 0 ? 7 : jsDow;
  return { iso: iso, dayNum: dayNum, week: Math.floor(dayNum / 7), isoDow: isoDow };
}

function computeLiveEvergreenSlot_(sectionKey, activeCount, todayOpt) {
  if (!activeCount || activeCount <= 0) return -1;
  var today = todayOpt || dhakaTodayParts_();
  if (sectionKey === 'After class') {
    var days = today.dayNum - 3;
    var idx = Math.floor(days / 7) * 5 + (((days % 7) + 7) % 7);
    return ((idx % activeCount) + activeCount) % activeCount;
  }
  if (sectionKey === 'Holidays') return -1;
  return ((today.week % activeCount) + activeCount) % activeCount;
}

function isSectionScheduledToday_(sectionKey, isoDow) {
  if (sectionKey === 'After class') return [1, 2, 3, 4, 7].indexOf(isoDow) >= 0;
  if (sectionKey === 'Thursday' || sectionKey === 'Exam Thursday') return isoDow === 4;
  if (sectionKey === 'Friday' || sectionKey === 'Exam Friday') return isoDow === 5;
  if (sectionKey === 'Saturday' || sectionKey === 'Exam Saturday') return isoDow === 6;
  return false;
}

function listEvergreenMessages() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet || sheet.getLastRow() < 2) return [];
  var headers = sheet.getRange(1, 1, 1, 8).getDisplayValues()[0]
    .map(function (v) { return String(v || '').trim().toLowerCase(); });
  if (headers[0] !== 'active') return [];

  var rowCount = sheet.getLastRow() - 1;
  var rawRows = sheet.getRange(2, 1, rowCount, 8).getValues();
  var dispRows = sheet.getRange(2, 1, rowCount, 8).getDisplayValues();
  var items = [];
  var activeBySection = {};

  for (var i = 0; i < rawRows.length; i++) {
    var raw = rawRows[i];
    var disp = dispRows[i];
    var restBlank = true;
    for (var c = 1; c < 8; c++) {
      if (String(disp[c] || '').trim() !== '') {
        restBlank = false;
        break;
      }
    }
    if (restBlank) continue;
    var cat = String(disp[1] || '').trim();
    var secKey = getSectionByKey_(cat).key;
    var active = raw[0] === true || ['true', 'yes', '1'].indexOf(String(disp[0] || '').trim().toLowerCase()) >= 0;
    var item = {
      row: i + 2,
      section: secKey,
      active: active,
      category: cat,
      title: String(disp[2] || '').trim(),
      message: String(disp[3] || '').trim(),
      time: cleanTimeDisplay_(raw[4], disp[4]),
      delivery: String(disp[5] || '').trim(),
      style: String(disp[6] || '').trim(),
      openScreen: String(disp[7] || '').trim(),
      isLiveSlot: false,
      isLiveToday: false,
    };
    items.push(item);
    if (active) {
      if (!activeBySection[secKey]) activeBySection[secKey] = [];
      activeBySection[secKey].push(item);
    }
  }

  var today = dhakaTodayParts_();
  for (var key in activeBySection) {
    if (!Object.prototype.hasOwnProperty.call(activeBySection, key)) continue;
    var list = activeBySection[key];
    var slot = computeLiveEvergreenSlot_(key, list.length, today);
    if (slot >= 0 && slot < list.length) {
      list[slot].isLiveSlot = true;
      list[slot].isLiveToday = isSectionScheduledToday_(key, today.isoDow);
    }
  }
  return items;
}

function makeEvergreenMessageLiveToday(rowNumber) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet) throw new Error('Messages sheet not found.');
  var row = validateScheduledRow_(sheet, rowNumber);
  var items = listEvergreenMessages();
  var target = null;
  for (var i = 0; i < items.length; i++) {
    if (items[i].row === row) {
      target = items[i];
      break;
    }
  }
  if (!target) throw new Error('Select a populated message row on the Messages tab.');
  if (target.section === 'Holidays') {
    throw new Error('Holidays are matched by holiday name rather than weekly rotation.');
  }
  if (!target.active) {
    throw new Error('Enable this message first before making it live today.');
  }
  var activeInSection = items.filter(function (x) {
    return x.section === target.section && x.active;
  });
  var slot = computeLiveEvergreenSlot_(target.section, activeInSection.length);
  if (slot < 0 || slot >= activeInSection.length) {
    throw new Error('No active slot found for ' + target.section + '.');
  }
  var currentLive = activeInSection[slot];
  if (currentLive.row === target.row) {
    ss.toast('"' + target.title + '" is already in today\'s live slot (Row ' + target.row + ').', 'Amraust', 4);
    return items;
  }

  var aRange = sheet.getRange(target.row, 2, 1, 7);
  var bRange = sheet.getRange(currentLive.row, 2, 1, 7);
  var aVals = aRange.getValues();
  var bVals = bRange.getValues();
  aRange.setValues(bVals);
  bRange.setValues(aVals);
  if (SpreadsheetApp.flush) SpreadsheetApp.flush();

  ss.toast(
    'Moved "' + target.title + '" into ' + target.section + '\'s live slot (Row ' + currentLive.row + ').',
    'Amraust',
    5
  );
  return listEvergreenMessages();
}

function makeSelectedMessageLiveToday() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getActiveSheet();
  if (!sheet || sheet.getName() !== 'Messages') {
    throw new Error('Open the Messages tab and click a message row first.');
  }
  var row = sheet.getActiveCell().getRow();
  makeEvergreenMessageLiveToday(row);
}

function updateEvergreenMessage(payload) {
  var entry = validateEvergreenPayload_(payload);
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet) throw new Error('Messages sheet not found.');
  var row = validateScheduledRow_(sheet, payload.row);
  var sec = getSectionByKey_(entry.category);
  var holidayNames = sec.key === 'Holidays' ? listHolidayNames_() : null;
  writeEvergreenRow_(sheet, row, entry, sec, holidayNames);
  ss.toast('Updated "' + entry.title + '".', 'Amraust', 3);
  return listEvergreenMessages();
}

function toggleEvergreenMessageActive(rowNumber, nextActive) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet) throw new Error('Messages sheet not found.');
  var row = validateScheduledRow_(sheet, rowNumber);
  var flag = Boolean(nextActive);
  sheet.getRange(row, 1).setValue(flag);
  var title = String(sheet.getRange(row, 3).getDisplayValue() || 'message').trim();
  ss.toast((flag ? 'Enabled "' : 'Paused "') + title + '".', 'Amraust', 3);
  return listEvergreenMessages();
}

function deleteEvergreenMessage(rowNumber) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Messages');
  if (!sheet) throw new Error('Messages sheet not found.');
  var row = validateScheduledRow_(sheet, rowNumber);
  var title = String(sheet.getRange(row, 3).getDisplayValue() || 'message').trim();
  sheet.deleteRow(row);
  ss.toast('Deleted "' + title + '".', 'Amraust', 3);
  return listEvergreenMessages();
}

function listCategoryRules() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName('Message Rules');
  var existing = readExistingRuleMap_(sheet);
  return CATEGORY_SECTIONS.map(function (sec) {
    var prev = existing[sec.key.toLowerCase()];
    var def = sec.defaultRule;
    return {
      category: sec.key,
      active: prev ? prev.active : def.active,
      when: prev && prev.when ? prev.when : def.when,
      time: prev ? prev.time : def.time,
      delivery: prev && prev.delivery ? prev.delivery : def.delivery,
      style: prev && prev.style ? prev.style : def.style,
      openScreen: prev && prev.open ? prev.open : def.open,
      notes: prev && prev.notes ? prev.notes : def.notes,
      whenOptions: sec.whenOptions,
    };
  });
}

function saveCategoryRules(rulesList) {
  if (!Array.isArray(rulesList) || rulesList.length === 0) {
    throw new Error('No rules provided.');
  }
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var nextMap = {};
  for (var i = 0; i < rulesList.length; i++) {
    var item = rulesList[i];
    var sec = getSectionByKey_(item.category);
    if (String(item.category || '').trim().toLowerCase() !== sec.key.toLowerCase()) {
      throw new Error('Unknown category: ' + item.category);
    }
    var when = String(item.when || '').trim();
    var time = String(item.time || '').trim();
    if (!when || when.charAt(0) === '=' || time.charAt(0) === '=') {
      throw new Error('Formulas are not allowed in Message Rules.');
    }
    if (time) {
      var tLower = time.toLowerCase().replace(/\s+/g, ' ');
      if (tLower === 'all day' || tLower === 'all-day' || tLower === 'anytime') {
        time = '';
      } else if (/^\d{1,2}:\d{2}$/.test(time)) {
        time = formatTime12h_(time);
      } else if (!/^(0?[1-9]|1[0-2])(:[0-5][0-9])?\s*(am|pm)$/i.test(time)) {
        throw new Error('Invalid time for ' + sec.key + ': ' + time);
      }
    }
    var delivery = DELIVERY_OPTIONS.indexOf(item.delivery) >= 0 ? item.delivery : sec.defaultRule.delivery;
    var style = STYLE_OPTIONS.indexOf(item.style) >= 0 ? item.style : sec.defaultRule.style;
    var openScreen = OPEN_OPTIONS.indexOf(item.openScreen) >= 0 ? item.openScreen : sec.defaultRule.open;
    nextMap[sec.key.toLowerCase()] = {
      active: Boolean(item.active),
      when: when,
      time: time,
      delivery: delivery,
      style: style,
      open: openScreen,
      notes: String(item.notes || sec.defaultRule.notes).trim(),
    };
  }
  setupMessageRulesTab_(ss, nextMap);
  ss.toast('Saved category rules! Changes will publish automatically.', 'Amraust', 4);
  return listCategoryRules();
}

function openAddEvergreenDialog() {
  var html = HtmlService.createHtmlOutput(buildAddEvergreenDialogHtml_())
    .setWidth(460)
    .setHeight(580);
  SpreadsheetApp.getUi().showModalDialog(html, 'Add Evergreen Message');
}

function openManageEvergreenDialog() {
  var html = HtmlService.createHtmlOutput(buildManageEvergreenDialogHtml_())
    .setWidth(620)
    .setHeight(640);
  SpreadsheetApp.getUi().showModalDialog(html, 'Manage Evergreen Messages');
}

function openEditRulesDialog() {
  var html = HtmlService.createHtmlOutput(buildEditRulesDialogHtml_())
    .setWidth(680)
    .setHeight(600);
  SpreadsheetApp.getUi().showModalDialog(html, 'Edit Category Rules');
}

function buildAddEvergreenDialogHtml_() {
  var sectionOptions = CATEGORY_SECTIONS.map(function (s) {
    return '<option value="' + s.key + '">' + s.key + '</option>';
  }).join('');
  var holidayOptions = listHolidayNames_().map(function (h) {
    return '<option value="' + h.replace(/"/g, '&quot;') + '">' + h.replace(/</g, '&lt;') + '</option>';
  }).join('');
  var openOpts = OPEN_OPTIONS.map(function (o) { return '<option>' + o + '</option>'; }).join('');
  return [
    '<!DOCTYPE html><html><head><base target="_top"><style>',
    '*{box-sizing:border-box;font-family:"Google Sans",Arial,sans-serif;}',
    'body{margin:0;padding:16px 18px;background:#fbfefc;color:#10201a;font-size:13px;}',
    'label{display:block;font-weight:600;margin:11px 0 4px;}',
    '.row{display:flex;gap:10px;}.col{flex:1;}',
    'input,textarea,select{width:100%;padding:8px 10px;border:1px solid #c9dcd0;border-radius:10px;background:#fff;font-size:13px;}',
    'textarea{min-height:70px;resize:vertical;}',
    '.hint{font-size:11px;color:#50635a;margin-top:3px;}',
    '.check{display:flex;align-items:center;gap:8px;margin-top:10px;font-weight:500;}',
    '.check input{width:auto;}',
    '.err{display:none;color:#b91f2b;background:#fce9ea;padding:8px 10px;border-radius:8px;margin-top:10px;font-size:12px;}',
    '.actions{display:flex;justify-content:flex-end;gap:8px;margin-top:14px;}',
    '.btn{border:0;padding:9px 16px;border-radius:10px;cursor:pointer;font-weight:700;font-size:13px;}',
    '.btn-c{background:#e1f3e7;color:#10201a;}.btn-s{background:#0f7039;color:#fff;}',
    '.hidden{display:none;}',
    '</style></head><body>',
    '<label>Category</label><select id="sec" onchange="onSecChange()">' + sectionOptions + '</select>',
    '<div id="holWrap" class="hidden"><label>Holiday name</label><select id="hol">' + holidayOptions + '</select></div>',
    '<label>Title</label><input id="title" maxlength="100" placeholder="Short, friendly title" />',
    '<label>Message</label><textarea id="msg" maxlength="300" placeholder="Write the message students will read..."></textarea>',
    '<div class="hint">Optional overrides below — leave blank to inherit from Message Rules.</div>',
    '<div class="row"><div class="col"><label>Time (optional)</label><input id="time" placeholder="e.g. 8:30 PM" /></div>',
    '<div class="col"><label>Delivery (optional)</label><select id="del"><option value="">Use rule default</option><option>Notification</option><option>Home Card</option><option>Both</option></select></div></div>',
    '<div class="row"><div class="col"><label>Style (optional)</label><select id="sty"><option value="">Use rule default</option><option>Normal</option><option>Important</option><option>Celebration</option></select></div>',
    '<div class="col"><label>Open screen (optional)</label><select id="opn"><option value="">Use rule default</option>' + openOpts + '</select></div></div>',
    '<label class="check"><input id="act" type="checkbox" checked /> Active</label>',
    '<div class="err" id="err"></div>',
    '<div class="actions"><button type="button" class="btn btn-c" onclick="google.script.host.close()">Cancel</button>',
    '<button type="button" class="btn btn-s" id="save" onclick="submit()">Add Message</button></div>',
    '<script>',
    'function onSecChange(){document.getElementById("holWrap").classList.toggle("hidden",document.getElementById("sec").value!=="Holidays");}',
    'function showErr(m){var e=document.getElementById("err");e.textContent=m;e.style.display="block";}',
    'function submit(){document.getElementById("err").style.display="none";',
    'var s=document.getElementById("sec").value;var cat=s==="Holidays"?document.getElementById("hol").value:s;',
    'var b=document.getElementById("save");b.disabled=true;b.textContent="Saving...";',
    'google.script.run.withSuccessHandler(function(){google.script.host.close();})',
    '.withFailureHandler(function(err){b.disabled=false;b.textContent="Add Message";showErr(err.message||String(err));})',
    '.saveEvergreenMessage({category:cat,title:document.getElementById("title").value,message:document.getElementById("msg").value,',
    'time:document.getElementById("time").value,delivery:document.getElementById("del").value,style:document.getElementById("sty").value,',
    'openScreen:document.getElementById("opn").value,active:document.getElementById("act").checked});}',
    '</script></body></html>',
  ].join('\n');
}

function buildManageEvergreenDialogHtml_() {
  return [
    '<!DOCTYPE html><html><head><base target="_top"><style>',
    '*{box-sizing:border-box;font-family:"Google Sans",Arial,sans-serif;}',
    'body{margin:0;padding:14px 16px;background:#fbfefc;color:#10201a;font-size:13px;}',
    '.top{display:flex;gap:8px;align-items:center;margin-bottom:10px;flex-wrap:wrap;}',
    '.top input,.top select{padding:7px 9px;border:1px solid #c9dcd0;border-radius:8px;font-size:12px;background:#fff;}',
    '.top input{flex:1;min-width:140px;}',
    'button{font-family:inherit;cursor:pointer;border:0;border-radius:8px;font-weight:600;font-size:12px;padding:6px 10px;}',
    '.bp{background:#0f7039;color:#fff;}.bs{background:#e1f3e7;color:#10201a;}.bd{background:#fce9ea;color:#b91f2b;}.bdd{background:#b91f2b;color:#fff;}',
    '.list{max-height:495px;overflow-y:auto;display:flex;flex-direction:column;gap:8px;}',
    '.card{background:#f0f8f3;border:1px solid #d8e9de;border-radius:12px;padding:10px 12px;}.card.off{opacity:.68;}',
    '.head{display:flex;justify-content:space-between;gap:8px;font-weight:700;}',
    '.msg{margin:4px 0 6px;color:#50635a;font-size:12px;line-height:1.35;}',
    '.pills{display:flex;gap:5px;flex-wrap:wrap;}.pill{background:#fff;border:1px solid #d8e9de;border-radius:999px;padding:2px 8px;font-size:11px;font-weight:600;}.pill-live{background:#0f7039;border-color:#0f7039;color:#fff;}',
    '.acts{display:flex;gap:6px;justify-content:flex-end;margin-top:8px;}',
    '.editGrid{display:grid;grid-template-columns:1fr 1fr;gap:6px;margin-top:8px;}',
    '.editGrid input,.editGrid textarea,.editGrid select{width:100%;padding:6px 8px;border:1px solid #c9dcd0;border-radius:7px;font-size:12px;background:#fff;}',
    '.editGrid .full{grid-column:1 / -1;}',
    '.err{display:none;color:#b91f2b;background:#fce9ea;padding:8px;border-radius:8px;margin-bottom:8px;font-size:12px;}',
    '</style></head><body>',
    '<div class="top"><select id="filter" onchange="render()"><option value="All">All categories</option>',
    CATEGORY_SECTIONS.map(function (s) { return '<option>' + s.key + '</option>'; }).join(''),
    '</select><input id="q" placeholder="Search title or message..." oninput="render()" />',
    '<button type="button" class="bp" onclick="google.script.run.openAddEvergreenDialog()">+ Add</button></div>',
    '<div class="err" id="err"></div><div class="list" id="list"></div>',
    '<script>',
    'var DEL=' + JSON.stringify(DELIVERY_OPTIONS) + ';var STY=' + JSON.stringify(STYLE_OPTIONS) + ';var OPN=' + JSON.stringify(OPEN_OPTIONS) + ';',
    'var items=[];var confirmDel=null;var editingRow=null;var busy=false;',
    'function showErr(m){var e=document.getElementById("err");e.textContent=m;e.style.display="block";}',
    'function onData(d){items=Array.isArray(d)?d:[];confirmDel=null;editingRow=null;busy=false;render();}',
    'function onFail(e){busy=false;showErr(e&&e.message?e.message:String(e));render();}',
    'function pill(t){var s=document.createElement("span");s.className="pill";s.textContent=t;return s;}',
    'function mkOpt(opts,val){var s=document.createElement("select");var def=document.createElement("option");def.value="";def.textContent="(Rule default)";s.appendChild(def);opts.forEach(function(o){var op=document.createElement("option");op.value=o;op.textContent=o;if(o===val)op.selected=true;s.appendChild(op);});return s;}',
    'function render(){var f=document.getElementById("filter").value;var q=document.getElementById("q").value.trim().toLowerCase();',
    'var box=document.getElementById("list");box.textContent="";',
    'var shown=items.filter(function(x){return (f==="All"||x.section===f)&&(!q||x.title.toLowerCase().indexOf(q)>=0||x.message.toLowerCase().indexOf(q)>=0||x.category.toLowerCase().indexOf(q)>=0);});',
    'shown.forEach(function(x){var c=document.createElement("div");c.className="card"+(x.active?"":" off");',
    'if(editingRow===x.row){var g=document.createElement("div");g.className="editGrid";',
    'var tIn=document.createElement("input");tIn.className="full";tIn.maxLength=100;tIn.value=x.title;g.appendChild(tIn);',
    'var mIn=document.createElement("textarea");mIn.className="full";mIn.maxLength=300;mIn.rows=2;mIn.value=x.message;g.appendChild(mIn);',
    'var tmIn=document.createElement("input");tmIn.placeholder="Time (optional)";tmIn.value=x.time||"";g.appendChild(tmIn);',
    'var dIn=mkOpt(DEL,x.delivery);g.appendChild(dIn);var sIn=mkOpt(STY,x.style);g.appendChild(sIn);var oIn=mkOpt(OPN,x.openScreen);g.appendChild(oIn);',
    'c.appendChild(g);var ea=document.createElement("div");ea.className="acts";',
    'var cb=document.createElement("button");cb.className="bs";cb.textContent="Cancel";cb.onclick=function(){editingRow=null;render();};',
    'var sb=document.createElement("button");sb.className="bp";sb.textContent="Save";sb.onclick=function(){if(busy)return;busy=true;google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).updateEvergreenMessage({row:x.row,active:x.active,category:x.category,title:tIn.value,message:mIn.value,time:tmIn.value,delivery:dIn.value,style:sIn.value,openScreen:oIn.value});};',
    'ea.appendChild(cb);ea.appendChild(sb);c.appendChild(ea);box.appendChild(c);return;}',
    'var h=document.createElement("div");h.className="head";var t=document.createElement("div");t.textContent=x.title;',
    'var badges=document.createElement("div");badges.style.display="flex";badges.style.gap="4px";',
    'if(x.isLiveToday||x.isLiveSlot){var lp=pill(x.isLiveToday?"Live today":"Next slot");if(x.isLiveToday)lp.className="pill pill-live";badges.appendChild(lp);}',
    'badges.appendChild(pill(x.active?"Active":"Paused"));h.appendChild(t);h.appendChild(badges);c.appendChild(h);',
    'var m=document.createElement("div");m.className="msg";m.textContent=x.message;c.appendChild(m);',
    'var p=document.createElement("div");p.className="pills";p.appendChild(pill(x.category));',
    'if(x.time)p.appendChild(pill(x.time));if(x.delivery)p.appendChild(pill(x.delivery));',
    'if(x.style)p.appendChild(pill(x.style));if(x.openScreen)p.appendChild(pill("Opens "+x.openScreen));',
    'p.appendChild(pill("Row "+x.row));c.appendChild(p);',
    'var a=document.createElement("div");a.className="acts";',
    'if(x.active&&x.section!=="Holidays"&&!x.isLiveSlot){var lb=document.createElement("button");lb.className="bp";lb.textContent="Show today";lb.onclick=function(){if(busy)return;busy=true;google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).makeEvergreenMessageLiveToday(x.row);};a.appendChild(lb);}',
    'var eb=document.createElement("button");eb.className="bs";eb.textContent="Edit";eb.onclick=function(){editingRow=x.row;confirmDel=null;render();};',
    'var tb=document.createElement("button");tb.className="bs";tb.textContent=x.active?"Pause":"Enable";',
    'tb.onclick=function(){if(busy)return;busy=true;google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).toggleEvergreenMessageActive(x.row,!x.active);};',
    'var db=document.createElement("button");var cf=confirmDel===x.row;db.className=cf?"bdd":"bd";db.textContent=cf?"Confirm delete":"Delete";',
    'db.onclick=function(){if(busy)return;if(!cf){confirmDel=x.row;render();return;}busy=true;google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).deleteEvergreenMessage(x.row);};',
    'a.appendChild(eb);a.appendChild(tb);a.appendChild(db);c.appendChild(a);box.appendChild(c);});}',
    'google.script.run.withSuccessHandler(onData).withFailureHandler(onFail).listEvergreenMessages();',
    '</script></body></html>',
  ].join('\n');
}

function buildEditRulesDialogHtml_() {
  return [
    '<!DOCTYPE html><html><head><base target="_top"><style>',
    '*{box-sizing:border-box;font-family:"Google Sans",Arial,sans-serif;}',
    'body{margin:0;padding:14px 16px;background:#fbfefc;color:#10201a;font-size:12px;}',
    'table{width:100%;border-collapse:collapse;margin-top:8px;}',
    'th{text-align:left;background:#0f7039;color:#fff;padding:7px 6px;font-size:11px;}',
    'td{border-bottom:1px solid #d8e9de;padding:6px 4px;vertical-align:middle;}',
    'input[type=text],select{width:100%;padding:5px 6px;border:1px solid #c9dcd0;border-radius:6px;font-size:11.5px;background:#fff;}',
    '.cat{font-weight:700;white-space:nowrap;}',
    '.err{display:none;color:#b91f2b;background:#fce9ea;padding:8px;border-radius:8px;margin-top:8px;}',
    '.actions{display:flex;justify-content:flex-end;gap:8px;margin-top:14px;}',
    '.btn{border:0;padding:9px 16px;border-radius:10px;cursor:pointer;font-weight:700;font-size:12.5px;}',
    '.bc{background:#e1f3e7;color:#10201a;}.bs{background:#0f7039;color:#fff;}',
    '</style></head><body>',
    '<div><strong>Category Rules</strong> — control when and where each category appears across the app.</div>',
    '<table><thead><tr><th>On</th><th>Category</th><th>When</th><th>Time</th><th>Delivery</th><th>Style</th><th>Open</th></tr></thead><tbody id="tb"></tbody></table>',
    '<div class="err" id="err"></div>',
    '<div class="actions"><button type="button" class="btn bc" onclick="google.script.host.close()">Cancel</button>',
    '<button type="button" class="btn bs" id="save" onclick="save()">Save Rules</button></div>',
    '<script>',
    'var DEL=' + JSON.stringify(DELIVERY_OPTIONS) + ';var STY=' + JSON.stringify(STYLE_OPTIONS) + ';var OPN=' + JSON.stringify(OPEN_OPTIONS) + ';',
    'var rules=[];',
    'function mkSel(opts,val){var s=document.createElement("select");opts.forEach(function(o){var op=document.createElement("option");op.value=o;op.textContent=o;if(o===val)op.selected=true;s.appendChild(op);});return s;}',
    'function render(){var tb=document.getElementById("tb");tb.textContent="";',
    'rules.forEach(function(r,i){var tr=document.createElement("tr");',
    'var td0=document.createElement("td");var cb=document.createElement("input");cb.type="checkbox";cb.checked=r.active;cb.id="a"+i;td0.appendChild(cb);tr.appendChild(td0);',
    'var td1=document.createElement("td");td1.className="cat";td1.textContent=r.category;tr.appendChild(td1);',
    'var td2=document.createElement("td");var wEl=r.category==="Holidays"?mkSel(r.whenOptions,r.when):document.createElement("input");if(wEl.tagName==="INPUT"){wEl.type="text";wEl.value=r.when;}wEl.id="w"+i;td2.appendChild(wEl);tr.appendChild(td2);',
    'var td3=document.createElement("td");var tm=document.createElement("input");tm.type="text";tm.value=r.time||"";tm.placeholder="All day";tm.id="t"+i;td3.appendChild(tm);tr.appendChild(td3);',
    'var td4=document.createElement("td");var dl=mkSel(DEL,r.delivery);dl.id="d"+i;td4.appendChild(dl);tr.appendChild(td4);',
    'var td5=document.createElement("td");var st=mkSel(STY,r.style);st.id="s"+i;td5.appendChild(st);tr.appendChild(td5);',
    'var td6=document.createElement("td");var op=mkSel(OPN,r.openScreen);op.id="o"+i;td6.appendChild(op);tr.appendChild(td6);',
    'tb.appendChild(tr);});}',
    'function save(){var err=document.getElementById("err");err.style.display="none";var btn=document.getElementById("save");btn.disabled=true;btn.textContent="Saving...";',
    'var next=rules.map(function(r,i){return {category:r.category,active:document.getElementById("a"+i).checked,when:document.getElementById("w"+i).value,',
    'time:document.getElementById("t"+i).value,delivery:document.getElementById("d"+i).value,style:document.getElementById("s"+i).value,',
    'openScreen:document.getElementById("o"+i).value,notes:r.notes};});',
    'google.script.run.withSuccessHandler(function(){google.script.host.close();})',
    '.withFailureHandler(function(e){btn.disabled=false;btn.textContent="Save Rules";err.textContent=e.message||String(e);err.style.display="block";})',
    '.saveCategoryRules(next);}',
    'google.script.run.withSuccessHandler(function(d){rules=d;render();}).listCategoryRules();',
    '</script></body></html>',
  ].join('\n');
}
