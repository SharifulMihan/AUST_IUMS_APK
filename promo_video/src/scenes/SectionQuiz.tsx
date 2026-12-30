import { AbsoluteFill, Img } from 'remotion';
import { Check, UsersRound } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Crop, Detail, Device, Head, Target } from '../components/Story';
import { app, title } from '../theme';
import { center, pop, reveal, smooth, tween, useStage } from '../motion';
import { classmatePortraits, portraitSource } from '../portraits';

// The confirmation expands from the Share button. Demo portraits surround
// the quiz tile captured from Flutter.
function Broadcast({ at, end }: { at: number; end: number }) {
  const { f, w, h, tall } = useStage();
  const t = f - at;
  const cover = tween(t, 0, 37, smooth),
    leave = tween(f, end - 33, 33, smooth);
  if (t < 0 || f >= end) return null;
  const x = w / 2,
    y = h / 2 + (tall ? 35 : 52);
  const initialX = tall ? 540 : 1442,
    initialY = tall ? 1235 : 853;
  return (
    <AbsoluteFill
      style={{
        clipPath: `circle(${cover * 126}% at ${initialX}px ${initialY}px)`,
        opacity: 1 - leave,
        transform: `scale(${1 + leave * 0.065})`,
      }}
    >
      <AmbientBackdrop mode="executive" />
      <div style={{ ...center(x, tall ? 225 : 127), width: w - 80, textAlign: 'center', color: 'white' }}>
        <div
          style={{
            ...reveal(t, 21),
            fontFamily: title,
            fontSize: tall ? 88 : 95,
            fontWeight: 800,
            letterSpacing: '-.045em',
            lineHeight: 1.12,
          }}
        >
          One tap.{tall ? <br /> : ' '}
          <span style={{ color: app.yellow }}>A whole section.</span>
        </div>
        <div style={{ ...reveal(t, 30), fontSize: tall ? 39 : 43, marginTop: 22 }}>
          Every classmate gets the quiz on Home.
        </div>
      </div>
      {[0, 1, 2].map((i) => {
        const a = tween(t, 31 + i * 25, 160, smooth);
        return (
          <div
            key={i}
            style={{
              ...center(x, y, `scale(${0.22 + a})`),
              width: tall ? 1040 : 1440,
              height: tall ? 1140 : 680,
              borderRadius: '50%',
              border: '3px solid #a7f3d0',
              opacity: 0.36 * (1 - a),
            }}
          />
        );
      })}
      {classmatePortraits.map((portrait, i) => {
        const j = i % 5;
        const sign = i < 5 ? -1 : 1;
        const dx = tall ? (j - 2) * 196 : sign * (543 + 115 * Math.cos((j - 2) * 0.79));
        const dy = tall ? sign * (451 + 92 * Math.cos((j - 2) * 0.79)) : (j - 2) * 143;
        const arrival = 52 + i * 6,
          progress = tween(t, arrival - 14, 32, smooth);
        const diameter = tall ? 128 : 106;
        return (
          <div key={portrait}>
            <div
              style={{
                position: 'absolute',
                left: x,
                top: y,
                height: 3,
                width: Math.hypot(dx, dy),
                background: '#8beac08a',
                transformOrigin: 'left',
                transform: `rotate(${Math.atan2(dy, dx)}rad) scaleX(${progress})`,
              }}
            />
            <div
              style={{
                ...center(x + dx * progress, y + dy * progress),
                width: 18,
                height: 18,
                borderRadius: 30,
                background: app.yellow,
                opacity: 1 - progress,
              }}
            />
            <div
              style={{
                ...center(x + dx, y + dy, `scale(${pop(t, arrival, 16, 153)})`),
                width: diameter,
                height: diameter,
                borderRadius: '50%',
                boxShadow: '0 15px 30px #06261e38',
              }}
            >
              <Img
                src={portraitSource(portrait)}
                alt=""
                style={{
                  display: 'block',
                  width: '100%',
                  height: '100%',
                  borderRadius: '50%',
                  border: '3px solid #d3f2dd',
                  boxSizing: 'border-box',
                  objectFit: 'cover',
                }}
              />
              <div
                style={{
                  position: 'absolute',
                  bottom: -4,
                  right: -5,
                  width: 43,
                  height: 43,
                  borderRadius: 42,
                  display: 'grid',
                  placeItems: 'center',
                  background: app.yellow,
                  color: app.ink,
                  transform: `scale(${pop(t, arrival + 16)})`,
                }}
              >
                <Check size={31} strokeWidth={3} />
              </div>
            </div>
          </div>
        );
      })}
      <div style={{ ...center(x, y, `scale(${pop(t, 26, 18, 136) * (1 + 0.018 * Math.sin(t / 92))})`) }}>
        <Crop screen="shared" rect={[20, 71, 350, 119]} width={tall ? 900 : 821} />
      </div>
      <div style={{ ...center(x, tall ? 1670 : 961), color: 'white', whiteSpace: 'nowrap' }}>
        <div
          style={{
            ...reveal(t, 93),
            fontSize: tall ? 40 : 38,
            fontWeight: 500,
            display: 'flex',
            gap: 20,
            alignItems: 'center',
          }}
        >
          <UsersRound size={48} color={app.yellow} /> Shared with CSE 2/1 • Section B
        </div>
      </div>
    </AbsoluteFill>
  );
}

function Countdown({
  theory = false,
  at,
  until,
  base,
}: {
  theory?: boolean;
  at: number;
  until?: number;
  base: number;
}) {
  const { f } = useStage();
  const seconds = 32 - Math.floor((f - base) / 60);
  return (
    <Detail at={at} until={until} y={745} ty={1652}>
      <div style={{ display: 'grid', gap: 21 }}>
        <Crop screen="shared" rect={[20, theory ? 197 : 71, 350, 119]} width={774} />
        <div
          style={{
            ...reveal(f, at + 8),
            display: 'flex',
            justifyContent: 'space-between',
            padding: '0 12px',
            fontFamily: title,
            fontSize: 42,
            fontWeight: 700,
          }}
        >
          <span>{theory ? 'Theory quiz' : 'Lab quiz'}</span>
          <span style={{ color: app.fill }}>
            {theory ? '04d   04h' : '03d   00h'} &nbsp; 17m &nbsp; {seconds}s
          </span>
        </div>
      </div>
    </Detail>
  );
}

export function SectionQuiz() {
  const { f, extended } = useStage();
  const [choose, select, share, back, theory] = extended
    ? [226, 285, 459, 766, 954]
    : [135, 176, 280, 467, 596];
  return (
    <>
      <AmbientBackdrop />
      <Head
        lines={['Schedule a', 'lab quiz.']}
        sub="Add the course, time and room."
        until={choose}
        size={98}
      />
      <Head
        lines={['Share it with', 'your section.']}
        at={choose}
        until={share + 48}
        size={98}
        sub="Choose Section B instead of Only me."
      />
      <Head
        lines={['One countdown', 'for everyone.']}
        at={back - 19}
        until={theory}
        size={96}
        sub="Your classmates can see the time, topic and room."
      />
      <Head
        lines={['A classmate adds', 'the theory quiz.']}
        at={theory}
        size={87}
        sub="Anyone in your section can add the next quiz."
      />
      <Device
        pages={[
          [0, 'add'],
          [extended ? 79 : 49, 'personal'],
          [select, 'schedule'],
          [share + 50, 'shared'],
        ]}
      >
        <Target x={109} y={616} at={select - 6} />
        <Target x={190} y={718} at={share - 17} />
      </Device>
      <Detail at={extended ? 84 : 50} ty={1634} until={choose}>
        <Crop screen="schedule" rect={[15, 293, 360, 135]} width={792} r={12} />
      </Detail>
      <Detail at={choose + 8} ty={1640} y={760} until={share + 35}>
        <div style={{ position: 'relative' }}>
          <Crop
            screen={f < select + 11 ? 'personal' : 'schedule'}
            rect={f < select + 11 ? [12, 566, 366, 190] : [12, 544, 366, 212]}
            width={700}
            r={16}
          />
          {f > select + 11 && (
            <div
              style={{
                position: 'absolute',
                inset: 0,
                transform: `scale(${1 + 0.06 * tween(f, share - 18, 24)})`,
                borderRadius: 32,
                border: '6px solid ' + app.yellow,
                opacity: tween(f, share - 22, 8) * (1 - tween(f, share - 7, 18)),
              }}
            />
          )}
        </div>
      </Detail>
      <Countdown at={back} until={theory} base={back} />
      <Countdown theory at={theory} base={back} />
      <Broadcast at={share} end={back} />
    </>
  );
}
