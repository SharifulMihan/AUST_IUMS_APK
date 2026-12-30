import type { ReactNode, CSSProperties } from 'react';
import { app, title, tracking } from '../theme';
import { pop, reveal, tween, useStage } from '../motion';

export function KineticText({
  lines,
  size,
  at = 10,
  align = 'left',
  style = {},
  mark = true,
}: {
  lines: string[];
  size: number;
  at?: number;
  align?: 'left' | 'center';
  style?: CSSProperties;
  mark?: boolean;
}) {
  const { f } = useStage();
  return (
    <div
      style={{
        fontFamily: title,
        fontWeight: 800,
        fontSize: size,
        letterSpacing: tracking,
        textAlign: align,
        lineHeight: 1.14,
        ...style,
      }}
    >
      {lines.map((line, i) => {
        const start = at + i * 5;
        const accent = i === lines.length - 1;
        return (
          <div
            key={line}
            style={{
              overflow: 'hidden',
              margin: '-.08em -.15em',
              padding: '.08em .15em',
              whiteSpace: 'nowrap',
            }}
          >
            <div
              style={{
                ...reveal(f, start),
                clipPath: `inset(-10% -2% ${100 - 110 * tween(f, start, 32)}% -2%)`,
              }}
            >
              <span
                style={{
                  display: 'inline-block',
                  position: 'relative',
                  color: accent ? app.action : undefined,
                }}
              >
                {mark && accent && (
                  <span
                    style={{
                      position: 'absolute',
                      background: app.yellow,
                      zIndex: -1,
                      left: '0%',
                      bottom: '.04em',
                      height: '.21em',
                      width: '100%',
                      borderRadius: '5px 12px 6px 10px',
                      transformOrigin: 'left',
                      transform: `rotate(-1.1deg) scaleX(${pop(f, start + 13, 21, 126)})`,
                    }}
                  />
                )}
                {line}
              </span>
            </div>
          </div>
        );
      })}
    </div>
  );
}

export function Copy({
  children,
  x,
  y,
  width,
  centered = false,
}: {
  children: ReactNode;
  x: number;
  y: number;
  width: number;
  centered?: boolean;
}) {
  return (
    <div style={{ position: 'absolute', top: y, left: x, width, textAlign: centered ? 'center' : 'left' }}>
      {children}
    </div>
  );
}
export function Sub({
  children,
  at = 28,
  style,
}: {
  children: ReactNode;
  at?: number;
  style?: CSSProperties;
}) {
  const { f, tall } = useStage();
  return (
    <div
      style={{
        ...reveal(f, at),
        color: app.muted,
        fontSize: tall ? 39 : 36,
        lineHeight: 1.32,
        fontWeight: 400,
        marginTop: 32,
        ...style,
      }}
    >
      {children}
    </div>
  );
}
