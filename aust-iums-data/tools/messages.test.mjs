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
