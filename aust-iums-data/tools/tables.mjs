import { readFileSync } from 'node:fs';

import { headers, days } from './columns.mjs';
export { headers, days };
const flag = (v) => (v ? 'Yes' : 'No');
const time = (m) =>
  m == null
    ? ''
    : String(Math.floor(m / 60)).padStart(2, '0') +
      ':' +
      String(m % 60).padStart(2, '0');

export function seed() {
  const read = (path) =>
    JSON.parse(readFileSync(new URL('../' + path, import.meta.url)));
  const manifest = read('manifest.json');
  const { routine, calendar, holidays, bus } = Object.fromEntries(
    Object.entries(manifest.files).map(([k, v]) => [k, read(v.path)]),
  );
  const rows = Object.fromEntries(
    Object.entries(headers).map(([k, v]) => [k, [v]]),
  );
  rows.Settings.push(
    [
      'Term ID',
      calendar.termId,
      'Use lowercase letters and digits. Keep department terms current.',
    ],
    [
      'Term label',
      calendar.termLabel,
      'Use the semester name students should see.',
    ],
    [
      'Calendar reference',
      calendar.officeOrderRef,
      'Enter the office order reference. Use Dhaka time throughout.',
    ],
    [
      'Holiday year',
      holidays.year,
      'Use YYYY-MM-DD for dates and HH:MM for departures.',
    ],
    [
      'Holiday title',
      holidays.title,
      'Update date labels and badges when dates change.',
    ],
    [
      'Holiday reference',
      holidays.officeOrderRef,
      'Keep service and trip IDs unchanged when retiming a bus.',
    ],
    [
      'Minimum app version',
      manifest.minAppVersion,
      'Valid edits publish automatically. Keep private data out of these tabs.',
    ],
  );
  for (const b of bus) {
    rows.Buses.push([
      b.id,
      b.name,
      b.bn,
      b.from ? 'From campus' : 'To campus',
      flag(b.sh),
      b.destination ?? '',
      b.stops.join(' | '),
    ]);
    b.times.forEach(([dep, arr], i) =>
      rows.Trips.push([b.id, b.tripIds[i], time(dep), time(arr)]),
    );
  }
  for (const d of routine.departments) {
    rows.Departments.push([d.code, d.program, d.term]);
    for (const sem of d.semesters)
      for (const [section, slots] of Object.entries(sem.sections)) {
        for (const x of slots)
          rows.Routines.push([
            d.code,
            sem.year,
            sem.semester,
            section,
            days[x.d],
            time(x.s),
            time(x.e),
            x.c,
            x.b,
            x.g,
            x.t,
            x.r,
            x.i,
            flag(x.l),
            sem.id,
          ]);
      }
  }
  for (const x of calendar.events)
    rows.Calendar.push([
      x.id,
      x.title,
      x.shortTitle,
      x.startDate,
      x.endDate,
      flag(x.isMajorExam),
      x.dateRangeLabel,
      x.details,
    ]);
  for (const x of holidays.holidays)
    rows.Holidays.push([
      x.id,
      x.name,
      x.startDate,
      x.endDate,
      flag(x.subjectToMoon),
      x.dateLabel,
      x.dayLabel,
      x.monthShort,
      x.dayBadge,
    ]);
  for (const x of manifest.syncWindows)
    rows.Sync.push([x.from, x.to, x.reason]);
  return rows;
}
