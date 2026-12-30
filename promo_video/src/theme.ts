import { getInfo as jakarta } from '@remotion/google-fonts/PlusJakartaSans';
import { getInfo as roboto } from '@remotion/google-fonts/Roboto';
import { staticFile, delayRender, continueRender, cancelRender } from 'remotion';

// The two local variable files come from the latin URLs in the pinned Google
// Fonts package. No network connection is required during a render.
function register(info: ReturnType<typeof jakarta> | ReturnType<typeof roboto>, weight: string) {
  if (typeof document !== 'undefined') {
    const ready = delayRender('Load ' + info.fontFamily);
    const face = new FontFace(
      info.fontFamily,
      `url("${staticFile('fonts/' + info.importName + '.woff2')}")`,
      { weight },
    );
    face
      .load()
      .then(() => {
        document.fonts.add(face);
        continueRender(ready);
      })
      .catch(cancelRender);
  }
  return info.fontFamily;
}
export const title = register(jakarta(), '600 800');
export const body = register(roboto(), '400 600');
export const tracking = '-0.03em';
export const shadow = '0 18px 48px rgba(6, 78, 59, 0.12)';
export const radius = { card: 20, button: 14, chip: 10, badge: 999 };
export const campaign = {
  canvas: '#F5F8F6',
  splash: 'radial-gradient(circle, #ECFDF5 0%, #F8FCFA 48%, #FFFFFF 100%)',
  surface: '#FFFFFF',
  subtle: '#EDF3EF',
  outline: '#D9E5DE',
  border: '1px solid #D9E5DE',
  ink: '#0F172A',
  muted: '#4F6258',
  primary: '#0A6836',
  splashEmerald: '#047857',
  deep: '#064E3B',
  active: '#10B981',
  executive: 'linear-gradient(135deg, #0F1E2E 0%, #10313A 52%, #0A4F3C 100%)',
  mint: '#A7F3D0',
  glow: '#34D399',
  sky: '#38BDF8',
  success: ['#15803D', '#DCFCE7'],
  warning: ['#B45309', '#FEF3C7'],
  danger: ['#B91C1C', '#FEE2E2'],
  badge: '#EF4444',
  info: ['#0369A1', '#E0F2FE'],
  courses: ['#0A6836', '#0284C7', '#0D9488', '#7C3AED', '#D97706', '#BE185D'],
};
// Current Flutter light scheme, lib/design/tokens/app_tokens.dart
export const app = {
  canvas: '#FBFEFC',
  surface: '#FFFFFF',
  card: '#EDF7F1',
  tint: '#DBF1E2',
  ink: '#10201A',
  muted: '#50635A',
  fill: '#0F7039',
  action: '#0E6B37',
  onFillMuted: '#D3F2DD',
  yellow: '#FFE645',
  line: '#D8E9DE',
  lab: '#EAF0F7',
  labAccent: '#2B4C7E',
  radius: { tile: 14, field: 16, card: 22, hero: 24, pill: 999 },
};
export const screens = {
  schedule: 'quiz-compose',
  personal: 'quiz-private',
  add: 'quiz-empty',
  shared: 'section-quizzes',
  seven: 'fee-7',
  three: 'fee-3',
  one: 'fee-1',
  fees: 'fee-list',
  cse: 'all-cse',
  eee: 'all-eee',
  semester: 'all-semesters',
  eee31: 'all-eee-31',
  feed: 'club-feed',
  beforeFollow: 'club-before',
  following: 'club-follow',
  pic: 'carousel-0',
  idc: 'carousel-1',
  rc: 'carousel-2',
  before: 'notice-before',
  after: 'notice-after',
  alerts: 'story-alerts',
  login: '01_login',
  home: '02_home_dashboard',
  routine: '03_spring26_routine',
  results: '04_results_analytics',
  more: '05_more_services',
  holidays: '06_holidays_2027',
  week: '07_week',
  quiz: '08_quiz',
  pin: 'results',
  pin1: 'pin1',
  pin2: 'pin2',
  pin3: 'pin3',
  pin4: 'pin4',
  notices: 'notices',
  profile: 'profile',
  payments: 'payments',
  clubs: 'clubs-dark',
  all: 'all-routines',
  tablet: 'tablet-week',
};
export type Screen = keyof typeof screens;
export const source = (key: Screen) => staticFile('assets/current/' + screens[key] + '.png');
