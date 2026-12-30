import { Img, staticFile } from 'remotion';
import { Bell, EyeOff, Pin, UsersRound, Timer } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { card } from '../components/Callouts';
import { KineticText, Copy, Sub } from '../components/KineticText';
import { PhoneMockup } from '../components/PhoneMockup';
import { app, title } from '../theme';
import { center, pop, reveal, tween, smooth, useStage } from '../motion';

function Countdown() {
  const { f } = useStage();
  const elapsed = Math.max(0, f - 120);
  const t = 33 * 86400 + 4 * 3600 + 28 * 60 + 4 - Math.floor(elapsed / 60);
  const digits = [Math.floor(t / 86400), Math.floor(t / 3600) % 24, Math.floor(t / 60) % 60, t % 60];
  return (
    <div
      style={{
        ...card,
        ...reveal(f, 120),
        padding: '23px 34px 28px',
        background: app.fill,
        color: 'white',
        border: 'none',
      }}
    >
      <div
        style={{
          display: 'flex',
          gap: 12,
          alignItems: 'center',
          fontSize: 28,
          fontWeight: 500,
          color: app.onFillMuted,
        }}
      >
        <Timer size={31} />
        Midterm exams
      </div>
      <div
        style={{ display: 'flex', gap: 30, marginTop: 6, fontFamily: title, fontWeight: 800, fontSize: 55 }}
      >
        {digits.map((v, i) => (
          <span
            key={i}
            style={{ transform: i === 3 ? `translateY(${7 * (1 - pop(elapsed % 60, 0))}px)` : undefined }}
          >
            {String(v).padStart(2, '0')}
            <span style={{ fontSize: 30, color: i === 3 ? app.yellow : app.onFillMuted }}>{'dhms'[i]}</span>
          </span>
        ))}
      </div>
    </div>
  );
}
function SharedQuiz() {
  const { f } = useStage();
  return (
    <div style={{ ...card, ...reveal(f, 224), padding: '26px 31px' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 14, fontWeight: 600, fontSize: 32 }}>
        <UsersRound color={app.fill} size={37} />
        Shared with CSE 2/1 • Sec B
      </div>
      <div style={{ display: 'flex', gap: 12, marginTop: 19 }}>
        {(
          [
            [Pin, 'Pin'],
            [EyeOff, 'Hide'],
            [Bell, '24h Reminder'],
          ] as const
        ).map(([Icon, label], i) => (
          <div
            key={label}
            style={{
              ...reveal(f, 236 + 5 * i),
              display: 'flex',
              alignItems: 'center',
              gap: 8,
              fontWeight: 500,
              fontSize: 25,
              padding: '10px 15px',
              background: i === 0 && f >= 287 ? app.yellow : app.card,
              borderRadius: 14,
              transform: `scale(${1 + (i === 0 ? 0.08 : 0) * (tween(f, 281, 8) - tween(f, 290, 12))})`,
            }}
          >
            <Icon size={24} />
            {label}
          </div>
        ))}
      </div>
    </div>
  );
}
function Push() {
  const { f, w, tall } = useStage();
  const p = pop(f, 392, 20, 135);
  return (
    <div
      style={{
        ...center(tall ? w / 2 : 610, (tall ? 137 : 107) - 244 * (1 - p)),
        ...card,
        display: 'flex',
        alignItems: 'center',
        padding: '19px 32px',
        gap: 20,
        whiteSpace: 'nowrap',
        borderRadius: 34,
        fontSize: tall ? 31 : 32,
        fontWeight: 500,
        opacity: tween(f, 392, 16),
      }}
    >
      <Img src={staticFile('assets/app-icon.svg')} style={{ width: 62, height: 62, borderRadius: 16 }} />
      <div>
        Official AUST Notice{' '}
        <span style={{ color: app.muted, fontWeight: 400 }}>— Live from aust.edu/notice</span>
      </div>
      <div
        style={{
          width: 16,
          height: 16,
          borderRadius: '50%',
          background: app.fill,
          transform: `scale(${pop(f, 401)})`,
        }}
      />
    </div>
  );
}
export function Together() {
  const { tall, f } = useStage();
  const focus = tween(f, 9, 74, smooth) - tween(f, 81, 36, smooth);
  const quiz = tween(f, 89, 31, smooth),
    notice = tween(f, 437, 38, smooth);
  const depth = 0.98 + (0.025 * f) / 600;
  return (
    <>
      <AmbientBackdrop />
      <Copy x={tall ? 42 : 155} width={tall ? 996 : 865} y={tall ? 232 : 183} centered={tall}>
        <KineticText
          lines={tall ? ['Stay ahead together.'] : ['Stay ahead', 'together.']}
          size={tall ? 86 : 101}
          align={tall ? 'center' : 'left'}
        />
        <Sub style={{ maxWidth: tall ? 831 : 752, margin: tall ? '28px auto' : '24px 0' }}>
          Section-shared quizzes, exam countdowns &amp; live notices.
        </Sub>
      </Copy>
      <PhoneMockup
        screen={notice > 0 ? 'quiz' : 'home'}
        next={notice > 0 ? 'notices' : 'quiz'}
        mix={notice > 0 ? notice : quiz}
        width={(tall ? 394 : 408) * depth * (1 + 0.067 * focus)}
        x={tall ? 540 : 1403}
        y={tall ? 923 : 549}
        tilt={-9 + 9 * notice}
        roll={4 - 6 * quiz + 4 * notice}
        shineAt={314}
      />
      <div
        style={{
          position: 'absolute',
          left: tall ? 194 : 158,
          top: tall ? 1413 : 582,
          width: tall ? 692 : 636,
          display: 'grid',
          gap: 20,
          transform: `scale(${tall ? 1.02 : depth})`,
        }}
      >
        <Countdown />
        <SharedQuiz />
      </div>
      <Push />
    </>
  );
}
