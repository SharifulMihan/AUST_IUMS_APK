export interface LogoElementSpec {
  id: string;
  file: string;
  svgFile?: string;
  x: number;
  y: number;
  width: number;
  height: number;
  label: string;
}

export const LOGO_WIDTH = 2066;
export const LOGO_HEIGHT = 388;

export const BRAND_COLORS = {
  green: '#0F7039',
  greenGlow: '#158A47',
  greenDark: '#0A5229',
  white: '#FFFFFF',
  yellow: '#FFE645',
  yellowShade: '#F2C61B',
  tipDark: '#10201A',
  tagline: '#D3F2DD',
} as const;

export const LOGO_ELEMENTS = {
  matra: {
    id: 'matra',
    file: 'assets/logo/elements/matra.png',
    x: 0,
    y: 0,
    width: 1025,
    height: 71,
    label: 'Matra (top bar)',
  },
  char_a1: {
    id: 'char_a1',
    file: 'assets/logo/elements/char_a1.png',
    x: 21,
    y: 68,
    width: 237,
    height: 252,
    label: 'a (amর)',
  },
  char_m: {
    id: 'char_m',
    file: 'assets/logo/elements/char_m.png',
    x: 300,
    y: 68,
    width: 387,
    height: 246,
    label: 'm (amর)',
  },
  char_ro: {
    id: 'char_ro',
    file: 'assets/logo/elements/char_ro.png',
    x: 718,
    y: 68,
    width: 256,
    height: 248,
    label: 'র (body)',
  },
  dot_nukta: {
    id: 'dot_nukta',
    file: 'assets/logo/elements/dot_nukta.png',
    x: 749,
    y: 303,
    width: 85,
    height: 85,
    label: 'র (nukta dot)',
  },
  char_a2_bowl: {
    id: 'char_a2_bowl',
    file: 'assets/logo/elements/char_a2_bowl.png',
    x: 1047,
    y: 63,
    width: 255,
    height: 255,
    label: 'a (bowl ring)',
  },
  pencil: {
    id: 'pencil',
    file: 'assets/logo/elements/pencil.png',
    svgFile: 'assets/logo/elements/pencil.svg',
    x: 1261,
    y: 63,
    width: 86,
    height: 325,
    label: 'Pencil',
  },
  char_u: {
    id: 'char_u',
    file: 'assets/logo/elements/char_u.png',
    x: 1381,
    y: 74,
    width: 240,
    height: 246,
    label: 'u (aust)',
  },
  char_s: {
    id: 'char_s',
    file: 'assets/logo/elements/char_s.png',
    x: 1652,
    y: 68,
    width: 213,
    height: 253,
    label: 's (aust)',
  },
  char_t: {
    id: 'char_t',
    file: 'assets/logo/elements/char_t.png',
    x: 1872,
    y: 12,
    width: 194,
    height: 308,
    label: 't (aust)',
  },
} as const satisfies Record<string, LogoElementSpec>;

export const LOGO_ELEMENT_LIST: LogoElementSpec[] = [
  LOGO_ELEMENTS.matra,
  LOGO_ELEMENTS.char_a1,
  LOGO_ELEMENTS.char_m,
  LOGO_ELEMENTS.char_ro,
  LOGO_ELEMENTS.dot_nukta,
  LOGO_ELEMENTS.char_a2_bowl,
  LOGO_ELEMENTS.pencil,
  LOGO_ELEMENTS.char_u,
  LOGO_ELEMENTS.char_s,
  LOGO_ELEMENTS.char_t,
];

/** Exact tip coordinates inside the 2066x388 master canvas when resting. */
export const PENCIL_REST_TIP = {
  x: LOGO_ELEMENTS.pencil.x + LOGO_ELEMENTS.pencil.width / 2, // 1304
  y: LOGO_ELEMENTS.pencil.y + LOGO_ELEMENTS.pencil.height, // 388
} as const;
