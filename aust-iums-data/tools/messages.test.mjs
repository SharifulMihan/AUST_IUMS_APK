import assert from 'node:assert/strict';
import test from 'node:test';
import { encodeMessages } from '../cloud/messages.mjs';

const rows = [
  ['Occasion', 'Title', 'Message'],
  ...['After class', 'Thursday', 'Friday', 'Saturday', 'Other holiday']
    .map(key => [key, 'Title', 'Text']),
];

test('the public feed preserves order and ignores empty rows', () => {
  const extra = ['Friday', ' এক কাপ চা ', 'Review one page.'];
  assert.deepEqual(JSON.parse(encodeMessages([...rows, [], extra])), {
    schema: 1,
    rows: [...rows.slice(1), extra.map(v => v.trim())],
  });
});

test('reject incomplete edits, formulas and oversized messages', () => {
  assert.throws(() => encodeMessages(rows.slice(1)));
  assert.throws(() => encodeMessages(rows.slice(0, -1)));
  for (const row of [
    ['Friday'], ['Friday', ' ', 'Body'], ['Friday', 'Title', ' =AnotherTab!A1'],
    ['Friday', 'A'.repeat(101), 'Text'], ['Friday', 'Title', 'A'.repeat(301)],
  ]) assert.throws(() => encodeMessages([...rows, row]));
});
