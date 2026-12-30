import { CalendarClock, RotateCw, CircleAlert } from 'lucide-react';
import { AbsoluteFill } from 'remotion';
import { Grain } from '../components/AmbientBackdrop';
import { PencilVector } from '../components/PencilVector';
import { center, pop, smooth, tween, useStage } from '../motion';
import { app, title } from '../theme';

// Editorial desk shot. The four flaps roll independently at second boundaries.
export function ColdOpen() {
  const { w, h, tall, f, extended } = useStage();
  const tick = Math.floor(f / 60),
    phase = tween(f % 60, 0, 14, smooth);
  const read = (n: number) => (n === 0 ? '05:00' : '04:' + String(60 - n));
  const fees = extended ? 176 : 107,
    notice = extended ? 361 : 208;
  const exit = tween(f, fees, 43, smooth);
  const fold = tween(f, notice, 42, smooth);
  const close = tween(f, extended ? 564 : 334, extended ? 36 : 26, smooth);
  const paper = tall ? 0.81 : 1;
  const beat = pop(f, 3, 17);
  return (
    <AbsoluteFill style={{ background: '#c6e8cf', overflow: 'hidden', fontFamily: title }}>
      <AbsoluteFill style={{ background: 'radial-gradient(ellipse at 20% 15%, #fbfefa, transparent 75%)' }} />
      <div
        style={{
          ...center(
            w / 2,
            h / 2,
            `rotate(${-3 + 2.4 * beat - 3 * exit}deg) scale(${paper * (1.025 - (0.025 * f) / 240) * (1 - exit * 0.77)})`,
          ),
          width: 1170,
          height: 815,
          borderRadius: 14,
          background: app.canvas,
          boxShadow: '0 35px 85px #153e302e, 10px 10px #d5e8da, 16px 18px #f8fcfa',
          opacity: 1 - exit,
        }}
      >
        <AbsoluteFill
          style={{
            background: 'repeating-linear-gradient(0deg,transparent 0px 62px,#dcebe4 63px 65px)',
            borderRadius: 14,
          }}
        />
        <div style={{ position: 'absolute', left: 82, top: 0, bottom: 0, width: 3, background: '#efb6a6' }} />
        {Array.from({ length: 9 }, (_, i) => (
          <div
            key={i}
            style={{
              ...center(37, 75 + 82 * i),
              width: 23,
              height: 23,
              background: '#c0dfca',
              borderRadius: 40,
              boxShadow: 'inset 0 2px 6px #284a3e4d',
            }}
          />
        ))}
        <div
          style={{
            ...center(605, 144),
            fontWeight: 800,
            fontSize: 78,
            whiteSpace: 'nowrap',
            letterSpacing: '-.045em',
          }}
        >
          Lab quiz starts in
        </div>
        <div style={{ ...center(607, 396), display: 'flex', gap: 14, alignItems: 'center' }}>
          {read(tick)
            .split('')
            .map((digit, i) => {
              if (i === 2)
                return (
                  <div key={i} style={{ fontSize: 155, fontWeight: 800, marginTop: -45 }}>
                    :
                  </div>
                );
              const prev = read(Math.max(0, tick - 1))[i];
              const value = prev === digit ? 1 : phase;
              return (
                <div
                  key={i}
                  style={{
                    width: 193,
                    height: 288,
                    overflow: 'hidden',
                    position: 'relative',
                    fontWeight: 800,
                    color: 'white',
                    borderRadius: 26,
                    fontSize: 222,
                    background: app.ink,
                    boxShadow: '0 8px 0 #07130e,0 17px 25px #13251d27',
                  }}
                >
                  {[prev, digit].map((d, k) => (
                    <div key={k} style={{ ...center(96, 132 + 289 * (k - value)) }}>
                      {d}
                    </div>
                  ))}
                  <div
                    style={{ position: 'absolute', inset: '50% 0 auto', height: 4, background: '#07130eaa' }}
                  />
                </div>
              );
            })}
        </div>
        <svg
          width={1050}
          height={415}
          style={{ position: 'absolute', left: 80, top: 196, overflow: 'visible' }}
        >
          <path
            d="M840 6 C 540 -33 5 13 22 201 S 865 497 991 260 S 627 -8 428 7"
            fill="none"
            stroke="#c73230"
            strokeLinecap="round"
            strokeWidth="10"
            pathLength="1"
            strokeDasharray="1"
            strokeDashoffset={1 - tween(f, 18, 48, smooth)}
          />
        </svg>
        <PencilVector
          tipX={(tall ? 1000 : 1050) + 155 * tween(f, fees - 16, 33)}
          tipY={632}
          rotateDeg={tall ? 18 : 32 + 7 * beat}
          scaleY={tall ? 0.97 : 1.22}
          shadowStrength={0.85}
        />
      </div>
      {(
        [
          ['Today?!', extended ? 38 : 18, -596, -304, -8],
          ['Which room?', extended ? 62 : 29, 554, 251, 6],
          ['Wait. What quiz?!', extended ? 84 : 42, -53, 227, -4],
        ] as const
      ).map(([msg, at, x, y, angle], i) => {
        const p = pop(f, at, 16, 163),
          big = i === 2;
        const dx = tall ? [-250, 182, 0][i] : x,
          dy = tall ? [-418, 390, 189][i] : y;
        return (
          <div
            key={msg}
            style={{
              ...center(
                w / 2 + dx * (1 - exit),
                h / 2 + dy * (1 - exit),
                `rotate(${angle + 9 * (1 - p)}deg) scale(${p * (1 - exit)})`,
              ),
              fontWeight: 800,
              whiteSpace: 'nowrap',
              fontSize: big ? (tall ? 80 : 89) : 54,
              letterSpacing: '-.045em',
              borderRadius: big ? '38px 38px 38px 6px' : '36px 36px 7px 36px',
              padding: big ? '23px 49px 32px' : '21px 36px 28px',
              background: big ? app.yellow : app.fill,
              color: big ? app.ink : 'white',
              boxShadow: '0 18px 44px #051c1530',
            }}
          >
            {msg}
          </div>
        );
      })}
      <Paper at={fees} exit={fold}>
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 30,
            color: app.muted,
            fontSize: 46,
            fontWeight: 700,
          }}
        >
          <CalendarClock size={62} /> Tuition payment
        </div>
        <div style={{ fontSize: 100, fontWeight: 800, letterSpacing: '-.052em', marginTop: 60 }}>
          The deadline was
        </div>
        <div style={{ fontSize: 131, fontWeight: 800, letterSpacing: '-.05em', lineHeight: 1.15 }}>
          yesterday?
        </div>
        <div
          style={{
            marginTop: 65,
            borderTop: '4px dashed #d1dbd6',
            paddingTop: 37,
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
          }}
        >
          <span style={{ fontWeight: 600, color: app.muted, fontSize: 38 }}>Tuition fee</span>
          <div
            style={{
              color: '#b91c1c',
              border: '7px double',
              borderRadius: 14,
              padding: '9px 28px',
              fontWeight: 800,
              fontSize: 54,
              transform: `rotate(-6deg) scale(${1 + 0.84 * (1 - pop(f, fees + 47, 16))})`,
              opacity: tween(f, fees + 46, 8),
            }}
          >
            PAST DUE
          </div>
        </div>
      </Paper>
      <Paper at={notice} exit={close}>
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 24,
            fontSize: 43,
            fontWeight: 600,
            color: app.muted,
          }}
        >
          <RotateCw
            size={56}
            style={{
              transform: `rotate(${360 * (tween(f, notice + 9, 46, smooth) + tween(f, notice + 59, 50, smooth))}deg)`,
            }}
          />
          aust.edu/notice
        </div>
        <div
          style={{ fontSize: 92, fontWeight: 800, letterSpacing: '-.05em', lineHeight: 1.14, marginTop: 58 }}
        >
          I kept checking
          <br />
          the notice board.
        </div>
        <div
          style={{
            marginTop: 65,
            display: 'flex',
            gap: 20,
            alignItems: 'center',
            background: '#fee2e2',
            color: '#b91c1c',
            padding: '32px 26px',
            borderRadius: 21,
            transform: `scale(${pop(f, notice + (extended ? 70 : 38))})`,
            fontWeight: 700,
            fontSize: 49,
            letterSpacing: '-.03em',
          }}
        >
          <CircleAlert size={54} />
          Still missed the exam notice.
        </div>
      </Paper>
      <Grain />
    </AbsoluteFill>
  );
}
function Paper({ at, exit, children }: { at: number; exit: number; children: React.ReactNode }) {
  const { w, h, f, tall } = useStage();
  if (f < at || exit === 1) return null;
  const p = pop(f, at, 20, 135);
  return (
    <div
      style={{
        ...center(
          w / 2,
          h / 2 + 180 * (1 - p),
          `perspective(1800px) rotateX(${-23 * (1 - p)}deg) rotate(${-1.6 + 9 * (1 - p) + exit * 4 + 0.9 * Math.sin((f - at) / 120)}deg) scale(${(tall ? 0.84 : 1) * (1 - 0.14 * (1 - p) - 0.38 * exit)})`,
        ),
        width: 1120,
        height: 738,
        padding: '75px 82px',
        background: app.canvas,
        boxSizing: 'border-box',
        borderRadius: 18,
        opacity: tween(f, at, 18) * (1 - exit),
        boxShadow: '0 35px 80px #153e302e, 11px 12px 0 #e2ece5,20px 21px 0 white',
      }}
    >
      <div
        style={{
          width: 240,
          height: 62,
          position: 'absolute',
          top: -25,
          left: 438,
          background: '#ffed87cd',
          transform: 'rotate(-3deg)',
        }}
      />
      {children}
    </div>
  );
}
