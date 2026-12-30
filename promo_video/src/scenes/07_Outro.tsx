import { Img, staticFile, getInputProps } from 'remotion';
import { ArrowDownToLine } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { PhoneMockup } from '../components/PhoneMockup';
import { app, title, tracking } from '../theme';
import { center, pop, reveal, tween, useStage } from '../motion';

export function Outro() {
  const { tall, f, extended } = useStage();
  const x = tall ? 540 : 607,
    y = tall ? 613 : 541;
  const classic = !extended && getInputProps().edition === 'overview';
  const hold = classic ? 330 : extended ? 150 : 90;
  const drift = 1 + (0.022 * Math.min(f, hold)) / hold;
  const w = tall ? 357 : 382;
  return (
    <>
      <AmbientBackdrop mode="executive" side={-1} />
      {([-1, 1, 0] as const).map((side, i) => {
        const start = 16 + i * 5;
        const p = pop(f, start, 21, 124);
        const fan = pop(f, 49 + i * 5, 21, 120);
        return (
          <PhoneMockup
            key={side}
            screen={side === 0 ? (classic ? 'home' : 'pic') : side === 1 ? 'results' : 'routine'}
            x={x + side * (tall ? 256 : 294) * fan * drift}
            y={y + Math.abs(side) * 52 + 171 * (1 - p)}
            width={w * (side === 0 ? 1 : 0.87) * drift * (0.88 + 0.12 * p)}
            roll={side * 10 * fan}
            tilt={side * -14 * fan}
            pitch={5 * (1 - p)}
            opacity={tween(f, start, 32)}
            shineAt={(classic ? 87 : 56) + 18 * i}
          />
        );
      })}
      <div
        style={{
          ...center(tall ? 540 : 1515, tall ? 1335 : 539),
          width: tall ? 1000 : 760,
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          color: 'white',
        }}
      >
        <Img
          src={staticFile('assets/logo/logo-on-green.png')}
          style={{ ...reveal(f, classic ? 100 : extended ? 60 : 32), width: tall ? 709 : 586 }}
        />
        <div
          style={{
            ...reveal(f, classic ? 146 : extended ? 80 : 47),
            fontFamily: title,
            fontSize: tall ? 59 : 46,
            letterSpacing: tracking,
            fontWeight: 800,
            marginTop: 56,
            display: 'flex',
            alignItems: 'center',
            gap: 18,
          }}
        >
          <ArrowDownToLine color={app.yellow} size={51} />
          Download the Android APK
        </div>
      </div>
    </>
  );
}
