import { Img } from 'remotion';
import { app, source, type Screen } from '../theme';
import { center, tween, useStage, smooth } from '../motion';
import type { CSSProperties, ReactNode } from 'react';
import { featuredStudentPortrait, portraitSource } from '../portraits';

type Props = {
  screen: Screen;
  x: number;
  y: number;
  width: number;
  tilt?: number;
  roll?: number;
  pitch?: number;
  shineAt?: number;
  next?: Screen;
  mix?: number;
  zoom?: number;
  focus?: string;
  children?: ReactNode;
  opacity?: number;
  tablet?: boolean;
};

function PhoneScreen({ screen, style }: { screen: Screen; style: CSSProperties }) {
  return (
    <div style={{ position: 'relative', ...style }}>
      <Img src={source(screen)} style={{ width: '100%', display: 'block' }} />
      {screen === 'profile' && (
        <Img
          src={portraitSource(featuredStudentPortrait)}
          alt=""
          style={{
            position: 'absolute',
            // Match the avatar in the 390 × 844 logical-pixel Profile capture.
            left: `${(38 / 390) * 100}%`,
            top: `${(88.5 / 844) * 100}%`,
            width: `${(72 / 390) * 100}%`,
            aspectRatio: '1',
            borderRadius: '50%',
            objectFit: 'cover',
          }}
        />
      )}
    </div>
  );
}

// Android captures exclude the OS status area. Reserve separate space for the
// camera, so the entire Flutter viewport is visible at zoom=1.
export function PhoneMockup({
  screen,
  x,
  y,
  width: w,
  tilt = 0,
  roll = 0,
  pitch = 0,
  shineAt = 44,
  next,
  mix = 0,
  zoom = 1,
  focus = '50% 50%',
  children,
  opacity = 1,
  tablet = false,
}: Props) {
  const { f } = useStage();
  const edge = w * (tablet ? 0.026 : 0.0265),
    inner = w - 2 * edge,
    cap = tablet ? 0 : inner * 0.058;
  const h = inner * (tablet ? 1600 / 2560 : 2110 / 975) + cap + 2 * edge;
  const r = w * (tablet ? 0.041 : 0.125);
  const gleam = tween(f, shineAt, 114, smooth);
  const metal =
    'linear-gradient(128deg,#101b19 0%,#92a29d 10%,#192624 19%,#515f5b 56%,#c1cfc8 72%,#131c17 91%)';
  const glass =
    'linear-gradient(110deg, transparent 27%, #ffffff08 36%, #ffffff35 45%, #ffffff12 46%, transparent 61%)';
  return (
    <div
      style={{
        ...center(x, y, `perspective(2400px) rotateZ(${roll}deg) rotateY(${tilt}deg) rotateX(${pitch}deg)`),
        opacity,
        width: w,
        height: h,
        borderRadius: r,
        background: metal,
        boxShadow: `${-tilt * 0.48}px 4px 0 #293834, 0 42px 84px -20px #002a1c40, 0 16px 32px -12px #06241945, inset 0 0 2px 2px #ffffff80`,
      }}
    >
      {!tablet &&
        [0.206, 0.342].map((v, i) => (
          <div
            key={v}
            style={{
              position: 'absolute',
              right: -3,
              top: h * v,
              width: 5,
              height: h * (i ? 0.07 : 0.102),
              borderRadius: 3,
              background: metal,
            }}
          />
        ))}
      <div
        style={{ position: 'absolute', inset: w * 0.009, background: '#080d0b', borderRadius: r - w * 0.009 }}
      />
      <div
        style={{
          position: 'absolute',
          inset: edge,
          background: next === 'clubs' && mix > 0.5 ? 'black' : app.canvas,
          borderRadius: r - edge,
          overflow: 'hidden',
        }}
      >
        <div style={{ position: 'absolute', inset: `${cap}px 0 0`, overflow: 'hidden' }}>
          <div
            style={{ position: 'absolute', inset: 0, transform: `scale(${zoom})`, transformOrigin: focus }}
          >
            <PhoneScreen
              screen={screen}
              style={{
                opacity: 1 - mix,
                transform: `translateX(${-4 * mix}%)`,
              }}
            />
            {next && (
              <PhoneScreen
                screen={next}
                style={{
                  position: 'absolute',
                  width: '100%',
                  top: 0,
                  left: 0,
                  opacity: mix,
                  transform: `perspective(1200px) translateX(${11 * (1 - mix)}%) rotateY(${-9 * (1 - mix)}deg) scale(${0.98 + 0.02 * mix})`,
                }}
              />
            )}
          </div>
          {children}
        </div>
        {gleam > 0 && gleam < 1 && (
          <div
            style={{
              position: 'absolute',
              top: 0,
              bottom: 0,
              width: '220%',
              left: `${-200 + 316 * gleam}%`,
              background: glass,
            }}
          />
        )}
        {!tablet && (
          <div
            style={{
              ...center(inner / 2, cap * 0.58),
              background: 'radial-gradient(circle at 60% 33%, #34404e, #040708 44%)',
              width: w * 0.032,
              height: w * 0.032,
              borderRadius: '50%',
            }}
          />
        )}
      </div>
    </div>
  );
}
