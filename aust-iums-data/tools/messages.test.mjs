import assert from 'node:assert/strict';
import test from 'node:test';
import { encodeMessages, encodeMessagesV2 } from '../cloud/messages.mjs';

const rows = [
  ['Occasion', 'Title', 'Message'],
  ...['After class', 'Thursday', 'Friday', 'Saturday', 'Other holiday']
    .map((key) => [key, 'Title', 'Text']),
];

const scheduledHeader = [
  'ID', 'Active', 'Schedule', 'When', 'Time', 'Delivery', 'Title', 'Message', 'Style', 'Action',
];

test('the public feed preserves order and ignores empty rows', () => {
  const extra = ['Friday', ' এক কাপ চা ', 'Review one page.'];
  assert.deepEqual(JSON.parse(encodeMessages([...rows, [], extra])), {
    schema: 1,
    rows: [...rows.slice(1), extra.map((v) => v.trim())],
  });
});

test('reject incomplete edits, formulas and oversized messages', () => {
  assert.throws(() => encodeMessages(rows.slice(1)));
  assert.throws(() => encodeMessages(rows.slice(0, -1)));
  for (const row of [
    ['Friday'],
    ['Friday', ' ', 'Body'],
    ['Friday', 'Title', ' =AnotherTab!A1'],
    ['Friday', 'A'.repeat(101), 'Text'],
    ['Friday', 'Title', 'A'.repeat(301)],
  ]) {
    assert.throws(() => encodeMessages([...rows, row]));
  }
});

test('encodeMessagesV2 supports missing Scheduled tab and preserves v1 output', async () => {
  const res = await encodeMessagesV2(rows, null, null);
  assert.deepEqual(JSON.parse(res.v1Body), { schema: 1, rows: rows.slice(1) });
  assert.deepEqual(JSON.parse(res.v2Body), {
    schema: 2,
    evergreen: { rows: rows.slice(1) },
    scheduled: [],
  });
  assert.match(res.contentHash, /^[a-f0-9]{64}$/);
});

test('encodeMessagesV2 parses Date, Date Range, Days, serials, presets, defaults, and inactive rows', async () => {
  // 2027-01-15 in Google Sheets serial days from 1899-12-30
  const jan15Serial = (Date.UTC(2027, 0, 15) - Date.UTC(1899, 11, 30)) / 86400000;
  // 14:30 as fractional day
  const time1430 = (14 * 60 + 30) / 1440;

  const formulaRows = [
    scheduledHeader,
    ['', 'No', 'Invalid', 'bad-date', '', 'Wrong', '', '', '', ''],
    ['reg-1', 'Yes', 'Date', jan15Serial, time1430, 'Both', 'Registration', 'Complete course registration.', 'Important', '/payments'],
    ['', 'Yes', 'Date', '2027-02-05, 2027-02-01, 2027-02-01', '', 'Notification', 'Multi date', 'Reminder body.', '', ''],
    ['fest-27', 'Yes', 'Date Range', '2027-03-01 to 2027-03-03', '', 'Home Card', 'Spring Fest', 'Join us at campus.', 'Celebration', '/clubs'],
    ['wk-tip', 'Yes', 'Days', 'Weekdays', '8:30 PM', 'Both', 'Evening Check', 'Pack for tomorrow.', 'Normal', '/routine'],
    ['wknd', 'Yes', 'Days', 'Weekend, Mon', '10:00', 'Home Card', 'Weekend Note', 'Rest up.', '', ''],
  ];
  const formattedRows = [
    scheduledHeader,
    ['', 'No', 'Invalid', 'bad-date', '', 'Wrong', '', '', '', ''],
    ['reg-1', 'Yes', 'Date', '1/15/2027', '2:30 PM', 'Both', 'Registration', 'Complete course registration.', 'Important', '/payments'],
    ['', 'Yes', 'Date', '2027-02-05, 2027-02-01, 2027-02-01', '', 'Notification', 'Multi date', 'Reminder body.', '', ''],
    ['fest-27', 'Yes', 'Date Range', '2027-03-01 to 2027-03-03', '', 'Home Card', 'Spring Fest', 'Join us at campus.', 'Celebration', '/clubs'],
    ['wk-tip', 'Yes', 'Days', 'Weekdays', '8:30 PM', 'Both', 'Evening Check', 'Pack for tomorrow.', 'Normal', '/routine'],
    ['wknd', 'Yes', 'Days', 'Weekend, Mon', '10:00', 'Home Card', 'Weekend Note', 'Rest up.', '', ''],
  ];

  const { v2Body } = await encodeMessagesV2(rows, formulaRows, formattedRows);
  const parsed = JSON.parse(v2Body);
  assert.equal(parsed.schema, 2);
  assert.equal(parsed.scheduled.length, 5);

  assert.deepEqual(parsed.scheduled[0], {
    id: 'reg-1',
    schedule: 'date',
    dates: ['2027-01-15'],
    startDate: null,
    endDate: null,
    days: [],
    time: '14:30',
    delivery: 'both',
    title: 'Registration',
    message: 'Complete course registration.',
    style: 'important',
    action: '/payments',
  });
  assert.match(parsed.scheduled[1].id, /^auto_[a-f0-9]{12}$/);
  assert.deepEqual(parsed.scheduled[1].dates, ['2027-02-01', '2027-02-05']);
  assert.equal(parsed.scheduled[1].time, '09:00');
  assert.equal(parsed.scheduled[1].delivery, 'notification');

  assert.deepEqual(parsed.scheduled[2], {
    id: 'fest-27',
    schedule: 'date_range',
    dates: [],
    startDate: '2027-03-01',
    endDate: '2027-03-03',
    days: [],
    time: null,
    delivery: 'home_card',
    title: 'Spring Fest',
    message: 'Join us at campus.',
    style: 'celebration',
    action: '/clubs',
  });

  // Bangladesh/AUST weekdays: Sun(7), Mon(1), Tue(2), Wed(3), Thu(4)
  assert.deepEqual(parsed.scheduled[3].days, [1, 2, 3, 4, 7]);
  assert.equal(parsed.scheduled[3].time, '20:30');
  // Weekend: Fri(5), Sat(6) + Mon(1)
  assert.deepEqual(parsed.scheduled[4].days, [1, 5, 6]);
  assert.equal(parsed.scheduled[4].time, '10:00');
});

test('encodeMessagesV2 rejects formulas (even inactive), bad dates, bad actions, and duplicate IDs', async () => {
  const cases = [
    [scheduledHeader, ['', 'No', 'Date', '2027-01-10', '', 'Both', '=A1', 'Body', '', '']],
    [scheduledHeader, ['', 'Yes', 'Date', '2027-02-30', '', 'Both', 'Title', 'Body', '', '']],
    [scheduledHeader, ['', 'Yes', 'Date Range', '2027-01-10 to 2027-01-05', '', 'Both', 'Title', 'Body', '', '']],
    [scheduledHeader, ['', 'Yes', 'Date Range', '2027-01-01 to 2027-04-01', '', 'Both', 'Title', 'Body', '', '']],
    [scheduledHeader, ['', 'Yes', 'Date', '2027-01-10', '', 'Both', 'Title', 'Body', '', 'https://evil.example']],
    [
      scheduledHeader,
      ['dup', 'Yes', 'Date', '2027-01-10', '', 'Both', 'A', 'B', '', ''],
      ['dup', 'Yes', 'Date', '2027-01-11', '', 'Both', 'C', 'D', '', ''],
    ],
  ];
  for (const sheet of cases) {
    await assert.rejects(() => encodeMessagesV2(rows, sheet, sheet));
  }
});

test('date picker keeps the displayed day when a hidden time is noon or later', async () => {
  const header = [
    'Active', 'Title', 'Message', 'Delivery', 'Start Date', 'End Date', 'Days', 'Time', 'Style', 'Open',
  ];
  const row = [true, 'Join Your Club', 'You can join your favorite club', 'Both',
    46387.5, '', '', '9:10 PM', 'Important', 'None'];
  const range = [true, 'Range', 'Date range', 'Notification', 46387.5, 46388.99, '', '9:10 PM', '', ''];
  const { v2Body } = await encodeMessagesV2(rows, [header, row, range], [
    header,
    ['TRUE', ...row.slice(1, 4), '2026-12-31', ...row.slice(5)],
    ['TRUE', ...range.slice(1, 4), '2026-12-31', '2027-01-01', ...range.slice(6)],
  ]);
  const [club, period] = JSON.parse(v2Body).scheduled;
  assert.deepEqual(club.dates, ['2026-12-31']);
  assert.equal(club.time, '21:10');
  assert.equal(club.delivery, 'both');
  assert.equal(period.startDate, '2026-12-31');
  assert.equal(period.endDate, '2027-01-01');
});

test('encodeMessagesV2 supports easy checkbox/date-picker Scheduled layout', async () => {
  const easyHeader = [
    'Active', 'Title', 'Message', 'Delivery', 'Start Date', 'End Date', 'Days', 'Time', 'Style', 'Open',
  ];
  const jan15Serial = (Date.UTC(2027, 0, 15) - Date.UTC(1899, 11, 30)) / 86400000;
  const jan18Serial = (Date.UTC(2027, 0, 18) - Date.UTC(1899, 11, 30)) / 86400000;
  const time0830 = (8 * 60 + 30) / 1440;

  const formulaRows = [
    easyHeader,
    [false, '', '', '', '', '', '', '', '', ''], // blank pre-seeded checkbox row
    [false, 'Paused', 'Ignored', 'Both', jan15Serial, '', '', '8 PM', 'Normal', 'None'],
    [true, 'Registration Open', 'Complete it today.', 'Both', jan15Serial, '', '', '8 PM', 'Important', 'Payments'],
    [true, 'Spring Fest', 'Three days of fun.', 'Home Card', jan15Serial, jan18Serial, '', 'All day', 'Celebration', 'Clubs'],
    [true, 'Single Day Range', 'Same start/end collapses to date.', 'Notification', jan15Serial, jan15Serial, '', time0830, 'Normal', 'Notices'],
    [true, 'Weekday Prep', 'Pack your bag.', 'Both', '', '', 'Weekdays', '9 AM', '', 'Routine'],
    [true, 'Multi Day', 'Tue & Thu tip.', 'Home Card', '', '', 'Sun, Tue', '', 'Normal', 'None'],
  ];
  const formattedRows = [
    easyHeader,
    ['FALSE', '', '', '', '', '', '', '', '', ''],
    ['FALSE', 'Paused', 'Ignored', 'Both', '1/15/2027', '', '', '8 PM', 'Normal', 'None'],
    ['TRUE', 'Registration Open', 'Complete it today.', 'Both', '1/15/2027', '', '', '8 PM', 'Important', 'Payments'],
    ['TRUE', 'Spring Fest', 'Three days of fun.', 'Home Card', '1/15/2027', '1/18/2027', '', 'All day', 'Celebration', 'Clubs'],
    ['TRUE', 'Single Day Range', 'Same start/end collapses to date.', 'Notification', '1/15/2027', '1/15/2027', '', '8:30 AM', 'Normal', 'Notices'],
    ['TRUE', 'Weekday Prep', 'Pack your bag.', 'Both', '', '', 'Weekdays', '9 AM', '', 'Routine'],
    ['TRUE', 'Multi Day', 'Tue & Thu tip.', 'Home Card', '', '', 'Sun, Tue', '', 'Normal', 'None'],
  ];

  const { v2Body } = await encodeMessagesV2(rows, formulaRows, formattedRows);
  const parsed = JSON.parse(v2Body);
  assert.equal(parsed.scheduled.length, 5);

  assert.equal(parsed.scheduled[0].schedule, 'date');
  assert.deepEqual(parsed.scheduled[0].dates, ['2027-01-15']);
  assert.equal(parsed.scheduled[0].time, '20:00');
  assert.equal(parsed.scheduled[0].delivery, 'both');
  assert.equal(parsed.scheduled[0].style, 'important');
  assert.equal(parsed.scheduled[0].action, '/payments');

  assert.equal(parsed.scheduled[1].schedule, 'date_range');
  assert.equal(parsed.scheduled[1].startDate, '2027-01-15');
  assert.equal(parsed.scheduled[1].endDate, '2027-01-18');
  assert.equal(parsed.scheduled[1].time, null);
  assert.equal(parsed.scheduled[1].delivery, 'home_card');
  assert.equal(parsed.scheduled[1].action, '/clubs');

  assert.equal(parsed.scheduled[2].schedule, 'date');
  assert.deepEqual(parsed.scheduled[2].dates, ['2027-01-15']);
  assert.equal(parsed.scheduled[2].time, '08:30');
  assert.equal(parsed.scheduled[2].action, '/notices');

  assert.equal(parsed.scheduled[3].schedule, 'days');
  assert.deepEqual(parsed.scheduled[3].days, [1, 2, 3, 4, 7]);
  assert.equal(parsed.scheduled[3].time, '09:00');
  assert.equal(parsed.scheduled[3].action, '/routine');

  assert.equal(parsed.scheduled[4].schedule, 'days');
  assert.deepEqual(parsed.scheduled[4].days, [2, 7]);
  assert.equal(parsed.scheduled[4].time, null);
  assert.equal(parsed.scheduled[4].action, null);

  // Editing title/message in easy layout keeps the exact same stable auto-ID.
  const editedFormula = formulaRows.map((r, i) => (i === 3 ? [...r] : r));
  editedFormula[3][1] = 'Registration Extended';
  editedFormula[3][2] = 'Updated message text.';
  const editedFormatted = formattedRows.map((r, i) => (i === 3 ? [...r] : r));
  editedFormatted[3][1] = 'Registration Extended';
  editedFormatted[3][2] = 'Updated message text.';
  const edited = JSON.parse((await encodeMessagesV2(rows, editedFormula, editedFormatted)).v2Body);
  assert.equal(edited.scheduled[0].id, parsed.scheduled[0].id);

  // Validation errors for easy layout.
  const invalidCases = [
    [easyHeader, [true, 'Both', 'Msg', 'Both', jan15Serial, '', 'Fri', '', '', '']],
    [easyHeader, [true, 'EndOnly', 'Msg', 'Both', '', jan18Serial, '', '', '', '']],
    [easyHeader, [true, 'NoWhen', 'Msg', 'Both', '', '', '', '', '', '']],
    [easyHeader, [false, '=A1', 'Msg', 'Both', jan15Serial, '', '', '', '', '']],
    [easyHeader, [true, 'BadOpen', 'Msg', 'Both', jan15Serial, '', '', '', '', 'https://evil.example']],
  ];
  for (const sheet of invalidCases) {
    await assert.rejects(() => encodeMessagesV2(rows, sheet, sheet));
  }
});
