import type { ReactNode } from 'react';
import { Img, staticFile } from 'remotion';
import { app, shadow, source, type Screen } from '../theme';
import { center, pop, reveal, tween, useStage, smooth } from '../motion';
import { KineticText, Sub } from './KineticText';
import { PhoneMockup } from './PhoneMockup';

export type Page = [at: number, screen: Screen];
export function Device({
  pages,
  left = false,
  children,
  shift = 0,
}: {
  pages: Page[];
  left?: boolean;
  children?: ReactNode;
  shift?: number;
}) {
  const { f, tall } = useStage();
  const i = pages.filter(([at]) => f >= at).length - 1;
  const [at, next] = pages[Math.max(0, i)];
  const isDigit = /^pin[1-4]$/.test(next);
  const mix = i < 1 ? 0 : isDigit ? 1 : tween(f, at, 24, smooth);
  const side = left ? -1 : 1;
  return (
    <PhoneMockup
      x={tall ? 540 : left ? 480 : 1442}
      y={(tall ? 925 : 540) + shift + 64 * (1 - pop(f, 4, 21))}
      width={(tall ? 439 : 426) * (1 + 0.022 * Math.sin(f / 270))}
      tilt={side * (-7 + 4 * Math.sin(f / 130))}
      roll={side * (2.5 - 3 * Math.sin(f / 148))}
      opacity={tween(f, 0, 24)}
      screen={pages[Math.max(0, i - 1)][1]}
      next={i > 0 ? next : undefined}
      mix={mix}
      shineAt={isDigit ? -200 : at + 26}
    >
      {children}
    </PhoneMockup>
  );
}
export function Head({
  at = 7,
  until,
  lines,
  sub,
  left = false,
  size = 88,
  y = 186,
}: {
  at?: number;
  until?: number;
  lines: string[];
  sub?: string;
  left?: boolean;
  size?: number;
  y?: number;
}) {
  const { f, tall } = useStage();
  const exit = until ? tween(f, until - 16, 16, smooth) : 0;
  if (exit === 1 || f < at) return null;
  return (
    <div
      style={{
        position: 'absolute',
        top: tall ? 89 : y,
        left: tall ? 42 : left ? 875 : 131,
        width: tall ? 996 : 967,
        textAlign: tall ? 'center' : 'left',
        opacity: 1 - exit,
        transform: `translateY(${-18 * exit}px)`,
      }}
    >
      <KineticText
        at={at}
        align={tall ? 'center' : 'left'}
        lines={lines}
        size={tall ? Math.min(86, size) : size}
      />
      {sub && (
        <Sub
          at={at + 12}
          style={{
            marginTop: tall ? 23 : 32,
            maxWidth: tall ? 965 : 898,
            fontSize: tall ? 36 : 37,
            textWrap: 'balance',
          }}
        >
          {sub}
        </Sub>
      )}
    </div>
  );
}
export function Detail({
  children,
  left = false,
  y = 727,
  at = 22,
  until,
  ty = 1616,
}: {
  children: ReactNode;
  left?: boolean;
  y?: number;
  at?: number;
  until?: number;
  ty?: number;
}) {
  const { f, tall } = useStage();
  const exit = until ? tween(f, until - 15, 15, smooth) : 0;
  if (exit === 1 || f < at) return null;
  return (
    <div style={{ ...center(tall ? 540 : left ? 1300 : 556, tall ? ty : y), opacity: 1 - exit }}>
      <div
        style={{
          ...reveal(f, at),
          transform: `translateY(${22 * (1 - pop(f, at)) - exit * 16}px) scale(${1 - 0.025 * exit})`,
        }}
      >
        {children}
      </div>
    </div>
  );
}
// Native captures are measured in logical Flutter pixels. The source is 2.5x.
export function Crop({
  screen,
  rect,
  width = 806,
  r = 22,
}: {
  screen: Screen;
  rect: [number, number, number, number];
  width?: number;
  r?: number;
}) {
  const [x, y, w, h] = rect;
  const s = width / w;
  return (
    <div
      style={{
        width,
        height: h * s,
        position: 'relative',
        borderRadius: r * s,
        overflow: 'hidden',
        boxShadow: shadow,
        background: app.canvas,
      }}
    >
      <Img
        src={source(screen)}
        style={{ position: 'absolute', display: 'block', width: 390 * s, left: -x * s, top: -y * s }}
      />
    </div>
  );
}
export function Alert({ title, body, at }: { title: string; body: string; at: number }) {
  const { f } = useStage();
  return (
    <div
      style={{
        ...reveal(f, at, -25),
        display: 'flex',
        alignItems: 'center',
        gap: 23,
        width: 836,
        padding: '25px 29px',
        borderRadius: 37,
        background: 'white',
        border: '1px solid ' + app.line,
        boxShadow: shadow,
      }}
    >
      <Img src={staticFile('assets/app-icon.svg')} style={{ width: 79, height: 79, borderRadius: 22 }} />
      <div>
        <div style={{ fontSize: 34, fontWeight: 600, marginBottom: 6 }}>{title}</div>
        <div style={{ fontSize: 29, lineHeight: 1.23, color: app.muted }}>{body}</div>
      </div>
    </div>
  );
}
export function Target({ x, y, at }: { x: number; y: number; at: number }) {
  const { f } = useStage();
  const p = tween(f, at, 28);
  if (p === 0 || p === 1) return null;
  return (
    <div
      style={{
        ...center((100 * x) / 390, (100 * y) / 844, `scale(${0.4 + 1.2 * p})`),
        left: (x / 390) * 100 + '%',
        top: (y / 844) * 100 + '%',
        border: '3px solid ' + app.yellow,
        borderRadius: 100,
        width: 68,
        height: 68,
        background: app.yellow + '66',
        opacity: 1 - p * p,
      }}
    />
  );
}
