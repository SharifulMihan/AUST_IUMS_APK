import { sendFcmTopicMessage } from './fcm';
import type { Env } from './types';

const NOTICE_URL = 'https://aust.edu/notice';
const KV_LAST_NOTICE_IDS = 'lastNoticeIds';
const FOURTEEN_DAYS_MS = 14 * 24 * 60 * 60 * 1000;

export interface ScrapedNotice {
  id: string;
  title: string;
  summary: string;
  url: string;
  publishedAtMs: number | null;
}

const MONTHS: Record<string, number> = {
  jan: 0,
  january: 0,
  feb: 1,
  february: 1,
  mar: 2,
  march: 2,
  apr: 3,
  april: 3,
  may: 4,
  jun: 5,
  june: 5,
  jul: 6,
  july: 6,
  aug: 7,
  august: 7,
  sep: 8,
  sept: 8,
  september: 8,
  oct: 9,
  october: 9,
  nov: 10,
  november: 10,
  dec: 11,
  december: 11,
};

function decodeHtmlEntities(text: string): string {
  return text
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&nbsp;/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function stripTags(html: string): string {
  return decodeHtmlEntities(html.replace(/<[^>]*>/g, ' '));
}

export function parseAustDateMs(day: string, month: string, year: string): number | null {
  const d = Number.parseInt(day.trim(), 10);
  const y = Number.parseInt(year.trim(), 10);
  const mKey = month.trim().replace(/\.+$/, '').toLowerCase();
  const m = MONTHS[mKey];
  if (!Number.isFinite(d) || !Number.isFinite(y) || m === undefined) {
    return null;
  }
  if (d < 1 || d > 31 || y < 2000 || y > 2100) return null;
  return Date.UTC(y, m, d);
}

/**
 * Port of `AustNoticeService.parseNoticeListHtml` for Cloudflare Workers.
 */
export function parseNoticeListHtml(html: string): ScrapedNotice[] {
  const blocks = html.split(/class=["'][^"']*single_notice_wrapper[^"']*["']/i);
  const results: ScrapedNotice[] = [];
  const seen = new Set<string>();

  for (let i = 1; i < blocks.length; i++) {
    const chunk = blocks[i].slice(0, 6000);
    const hrefMatch = chunk.match(/href=["']([^"']*\/notice\/(\d+)[^"']*)["']/i);
    if (!hrefMatch) continue;

    const id = hrefMatch[2];
    if (seen.has(id)) continue;
    seen.add(id);

    const rawHref = hrefMatch[1].trim();
    const fullUrl = rawHref.startsWith('http')
      ? rawHref.replace(/^http:\/\//i, 'https://')
      : `https://aust.edu${rawHref.startsWith('/') ? '' : '/'}${rawHref}`;

    const titleMatch = chunk.match(
      /class=["'][^"']*news_title_homepage[^"']*["'][^>]*>([\s\S]*?)<\/[a-z0-9]+>/i,
    );
    const title = titleMatch ? stripTags(titleMatch[1]) : '';
    if (!title) continue;

    const dayMatch = chunk.match(/class=["'][^"']*\bday\b[^"']*["'][^>]*>([\s\S]*?)<\//i);
    const monthMatch = chunk.match(/class=["'][^"']*\bmonth\b[^"']*["'][^>]*>([\s\S]*?)<\//i);
    const yearMatch = chunk.match(/class=["'][^"']*\byear\b[^"']*["'][^>]*>([\s\S]*?)<\//i);
    const publishedAtMs = parseAustDateMs(
      dayMatch ? stripTags(dayMatch[1]) : '',
      monthMatch ? stripTags(monthMatch[1]) : '',
      yearMatch ? stripTags(yearMatch[1]) : '',
    );

    const excerptMatch = chunk.match(
      /class=["'][^"']*news_excerpt[^"']*["'][^>]*>([\s\S]*?)<\/[a-z0-9]+>/i,
    );
    let summary = excerptMatch ? stripTags(excerptMatch[1]) : title;
    summary = summary.replace(/\s*Read\s+More\s*$/i, '').trim() || title;

    results.push({ id, title, summary, url: fullUrl, publishedAtMs });
  }

  return results;
}

export function filterRecentNotices(
  notices: ScrapedNotice[],
  nowMs: number,
): ScrapedNotice[] {
  const startOfDayUtc =
    Date.UTC(
      new Date(nowMs).getUTCFullYear(),
      new Date(nowMs).getUTCMonth(),
      new Date(nowMs).getUTCDate(),
    );
  const cutoff = startOfDayUtc - FOURTEEN_DAYS_MS;
  return notices.filter(
    (n) => n.publishedAtMs !== null && n.publishedAtMs >= cutoff,
  );
}

/**
 * Cron `0 *\/6 * * *`: scrapes `aust.edu/notice`, seeds KV on first run
 * (no push storm), and pushes newly published recent notices to `all_users`.
 */
export async function checkAndPushNewNotices(env: Env): Promise<{
  seeded: boolean;
  pushed: number;
}> {
  const res = await fetch(NOTICE_URL, {
    headers: {
      Accept: 'text/html,application/xhtml+xml,*/*',
      'User-Agent': 'AUST-IUMS-Worker/2.0',
    },
  });
  if (!res.ok) {
    throw new Error(`aust.edu/notice returned HTTP ${res.status}`);
  }

  const html = await res.text();
  const parsed = parseNoticeListHtml(html);
  if (parsed.length === 0) {
    return { seeded: false, pushed: 0 };
  }

  const latestIds = parsed.slice(0, 50).map((n) => n.id);
  const storedRaw = await env.STATE.get(KV_LAST_NOTICE_IDS);

  // First run: only seed KV so existing notices do not cause a push storm.
  if (!storedRaw) {
    await env.STATE.put(KV_LAST_NOTICE_IDS, JSON.stringify(latestIds));
    return { seeded: true, pushed: 0 };
  }

  const seenSet = new Set<string>(JSON.parse(storedRaw) as string[]);
  const recent = filterRecentNotices(parsed, Date.now());
  const fresh = recent.filter((n) => !seenSet.has(n.id));

  if (fresh.length === 0) {
    return { seeded: false, pushed: 0 };
  }

  if (fresh.length <= 3) {
    for (const notice of fresh) {
      await sendFcmTopicMessage(env, {
        topic: 'all_users',
        title: 'New AUST Notice',
        body: notice.title,
        channelId: 'notices',
        data: {
          type: 'notice',
          noticeId: notice.id,
          url: notice.url,
          title: 'New AUST Notice',
          body: notice.title,
        },
      });
    }
  } else {
    await sendFcmTopicMessage(env, {
      topic: 'all_users',
      title: `${fresh.length} New AUST Notices`,
      body: fresh[0].title,
      channelId: 'notices',
      data: {
        type: 'notice',
        noticeId: fresh[0].id,
        url: NOTICE_URL,
        title: `${fresh.length} New AUST Notices`,
        body: fresh[0].title,
      },
    });
  }

  const mergedIds = [...latestIds, ...Array.from(seenSet)];
  const deduped = Array.from(new Set(mergedIds)).slice(0, 50);
  await env.STATE.put(KV_LAST_NOTICE_IDS, JSON.stringify(deduped));

  return { seeded: false, pushed: fresh.length };
}
