import { headers, days } from './columns.mjs';

function check(ok, message) {
  if (!ok) throw new Error(message);
}
function integer(value) {
  check(/^\d+$/.test(value), 'Expected an integer, found ' + value);
  return Number(value);
}
function flag(value) {
  check(['Yes', 'No'].includes(value), 'Expected Yes or No, found ' + value);
  return value === 'Yes';
}
function minute(value) {
  check(
    /^([01]\d|2[0-3]):[0-5]\d$/.test(value),
    'Expected HH:MM, found ' + value,
  );
  return Number(value.slice(0, 2)) * 60 + Number(value.slice(3));
}
function dates(start, end) {
  for (const s of [start, end]) {
    const iso = s.length === 10 ? s + 'T00:00:00' : s;
    check(
      new Date(iso + 'Z').toISOString() === iso + '.000Z',
      'Invalid date ' + s,
    );
  }
  check(start <= end, 'Reversed date range ' + start);
}
function unique(list, label) {
  check(new Set(list).size === list.length, 'Duplicate ' + label);
}
export function compile(tables) {
  function rows(key, convert) {
    const [header, ...body] = tables[key];
    check(
      JSON.stringify(header) === JSON.stringify(headers[key]),
      'Unexpected headers on ' + key,
    );
    return body.map((row, i) => {
      try {
        return convert(...header.map((_, j) => String(row[j] ?? '')));
      } catch (e) {
        throw new Error(key + ' row ' + (i + 2) + ': ' + e.message);
      }
    });
  }
  const settings = Object.fromEntries(rows('Settings', (k, v) => [k, v]));
  const termId = settings['Term ID'],
    termLabel = settings['Term label'];
  const departments = rows('Departments', (code, program, term) => ({
    code,
    program,
    term,
    semesters: [],
  }));
  unique(
    departments.map((x) => x.code),
    'department',
  );
  rows(
    'Routines',
    (code, y, n, section, day, start, end, c, b, g, t, r, i, lab, id) => {
      const dept = departments.find((x) => x.code === code);
      check(
        dept && /^[A-Za-z0-9_-]+$/.test(section),
        'Invalid department or section',
      );
      const year = integer(y),
        semester = integer(n);
      let sem = dept.semesters.find(
        (x) => x.year === year && x.semester === semester,
      );
      if (!sem) {
        sem = { id, year, semester, sections: Object.create(null) };
        dept.semesters.push(sem);
      }
      check(id && sem.id === id, 'Inconsistent semester ID');
      const d = days.indexOf(day),
        s = minute(start),
        e = minute(end);
      check(
        d >= 0 && s < e && c.trim() && t.trim(),
        'Invalid class day, time, code or title',
      );
      (sem.sections[section] ??= []).push({
        d,
        s,
        e,
        c,
        b,
        g,
        t,
        r,
        i,
        l: flag(lab),
      });
    },
  );
  for (const dept of departments)
    check(dept.semesters.length, 'Missing classes for ' + dept.code);
  const bus = rows(
    'Buses',
    (service, name, bn, direction, shuttle, destination, route) => {
      const id = integer(service),
        stops = route.split('|').map((x) => x.trim());
      check(
        id < 44000 && name.trim() && bn.trim() && stops.every(Boolean),
        'Invalid service or stops',
      );
      check(
        ['From campus', 'To campus'].includes(direction),
        'Invalid direction',
      );
      return {
        name,
        bn,
        from: direction === 'From campus',
        stops,
        sh: flag(shuttle),
        times: [],
        id,
        tripIds: [],
        ...(destination ? { destination } : {}),
      };
    },
  );
  unique(
    bus.map((x) => x.id),
    'service ID',
  );
  check(bus.length, 'No buses');
  rows('Trips', (service, trip, departure, arrival) => {
    const b = bus.find((x) => x.id === integer(service));
    check(
      b && /^[\w-]{1,48}$/.test(trip) && !b.tripIds.includes(trip),
      'Unknown bus or invalid trip ID',
    );
    const dep = minute(departure),
      arr = arrival ? minute(arrival) : null;
    check(
      (arr === null || arr >= dep) && !b.times.some((t) => t[0] === dep),
      'Invalid arrival or duplicate departure',
    );
    const pos = b.times.filter((t) => t[0] < dep).length;
    b.times.splice(pos, 0, [dep, arr]);
    b.tripIds.splice(pos, 0, trip);
  });
  for (const b of bus) check(b.times.length, 'No trips for bus ' + b.id);
  const events = rows(
    'Calendar',
    (
      id,
      title,
      shortTitle,
      startDate,
      endDate,
      exam,
      dateRangeLabel,
      details,
    ) => {
      dates(startDate, endDate);
      return {
        id,
        title,
        shortTitle,
        dateRangeLabel,
        details,
        startDate,
        endDate,
        isMajorExam: flag(exam),
      };
    },
  );
  const holidays = rows(
    'Holidays',
    (
      id,
      name,
      startDate,
      endDate,
      moon,
      dateLabel,
      dayLabel,
      monthShort,
      dayBadge,
    ) => {
      dates(startDate, endDate);
      return {
        id,
        name,
        startDate,
        endDate,
        dateLabel,
        dayLabel,
        monthShort,
        dayBadge,
        subjectToMoon: flag(moon),
      };
    },
  );
  for (const list of [events, holidays]) {
    unique(
      list.map((x) => x.id),
      'calendar or holiday ID',
    );
    list.sort((a, b) => a.startDate.localeCompare(b.startDate));
  }
  const syncWindows = rows('Sync', (from, to, reason) => {
    dates(from, to);
    return { from, to, reason };
  });
  return {
    currentTermId: termId,
    minAppVersion: settings['Minimum app version'],
    syncWindows,
    data: {
      routine: { schemaVersion: 1, updatedAt: termLabel, departments },
      calendar: {
        schemaVersion: 1,
        termId,
        termLabel,
        officeOrderRef: settings['Calendar reference'],
        events,
      },
      holidays: {
        schemaVersion: 1,
        year: integer(settings['Holiday year']),
        title: settings['Holiday title'],
        officeOrderRef: settings['Holiday reference'],
        holidays,
      },
      bus,
    },
  };
}
