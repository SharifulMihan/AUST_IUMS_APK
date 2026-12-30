import { AlarmClock, FileText, MessageSquareText, RotateCw, Bell } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { KineticText } from '../components/KineticText';
import { card } from '../components/Callouts';
import { app, campaign as c } from '../theme';
import { center, pop, reveal, tween, useStage, smooth } from '../motion';

const messages = [
  [RotateCw, 'iums.aust.edu', 'Session expired — Sign in again', c.danger, -3.6, -45],
  [FileText, 'Routine.pdf', 'Which room is CSE 3101?', c.warning, 3.2, 47],
  [MessageSquareText, 'Section chat', 'Wait… we had a quiz today?!', c.danger, -2.4, -68],
  [Bell, '3 days ago', 'New notice on aust.edu', c.warning, 3.8, 38],
] as const;
export function Problem() {
  const { f, w, h, tall } = useStage();
  const collapse = tween(f, 427, 45, smooth);
  const x = tall ? 540 : 1390,
    y = tall ? 1150 : 541;
  return (
    <>
      <AmbientBackdrop mode="rush" />
      <div
        style={{
          position: 'absolute',
          top: tall ? 213 : 294,
          left: tall ? 60 : 143,
          width: tall ? 960 : 810,
          opacity: 1 - collapse,
          transform: `scale(${1 + (0.022 * f) / 480 - 0.07 * collapse})`,
          textAlign: tall ? 'center' : 'left',
        }}
      >
        <div
          style={{
            ...reveal(f + 5),
            display: 'flex',
            justifyContent: tall ? 'center' : 'flex-start',
            alignItems: 'center',
            gap: 14,
            color: app.muted,
            fontSize: 34,
            fontWeight: 500,
            marginBottom: 32,
          }}
        >
          <AlarmClock size={38} /> 8:24 AM
        </div>
        <KineticText
          lines={
            tall ? ['Tired of digging', 'for your semester?'] : ['Tired of digging', 'for your', 'semester?']
          }
          at={5}
          align={tall ? 'center' : 'left'}
          size={tall ? 94 : 101}
        />
      </div>
      {messages.map(([Icon, label, msg, [ink, bg], angle, dx], i) => {
        const start = [46, 130, 214, 298][i],
          p = pop(f, start, 17),
          fall = tween(f, 421 + i * 5, 39, smooth);
        const cx = x + dx + (1 - p) * Math.sign(dx) * 165 + Math.cos(f / 65 + i) * 10;
        const cy = y + (i - 1.5) * (tall ? 229 : 193) + Math.sin(f / 69 + i) * 12;
        return (
          <div
            key={msg}
            style={{
              ...center(
                cx + (w / 2 - cx) * fall,
                cy + (h / 2 - cy) * fall,
                `rotate(${(angle + (1 - p) * 5) * (1 - fall)}deg) scale(${(0.94 + 0.06 * p) * (1 - fall)})`,
              ),
              opacity: 1 - fall,
            }}
          >
            <div
              style={{
                ...card,
                ...reveal(f, start),
                display: 'flex',
                alignItems: 'center',
                gap: 25,
                padding: '31px 37px',
                width: tall ? 824 : 738,
                borderRadius: 32,
              }}
            >
              <div
                style={{
                  background: bg,
                  color: ink,
                  width: 88,
                  height: 88,
                  display: 'grid',
                  placeItems: 'center',
                  borderRadius: 25,
                }}
              >
                <Icon size={43} strokeWidth={2} />
              </div>
              <div>
                <div style={{ fontSize: 26, color: ink, fontWeight: 500, marginBottom: 7 }}>{label}</div>
                <div style={{ fontSize: tall ? 40 : 36, fontWeight: 600, letterSpacing: '-.025em' }}>
                  {msg}
                </div>
              </div>
            </div>
          </div>
        );
      })}
    </>
  );
}
