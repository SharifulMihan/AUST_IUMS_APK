import { BadgeCheck } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Pill } from '../components/Callouts';
import { Copy, KineticText, Sub } from '../components/KineticText';
import { PhoneMockup } from '../components/PhoneMockup';
import { app, campaign as c } from '../theme';
import { pop, reveal, smooth, tween, useStage } from '../motion';

const departments = ['BBA', 'CE', 'CSE', 'EEE', 'IPE', 'ME', 'TE'];
export function Routine() {
  const { f, tall } = useStage();
  const pivot = tween(f, 110, 38, smooth),
    swap = tween(f, 230, 49, smooth);
  const tablet = pivot - swap,
    px = tall ? 540 : 495,
    py = tall ? 1121 : 542;
  const drift = 1 + (0.022 * f) / 480;
  return (
    <>
      <AmbientBackdrop side={-1} />
      <Copy x={tall ? 35 : 982} y={tall ? 105 : 232} width={tall ? 1010 : 907} centered={tall}>
        <KineticText
          lines={['Every class.', 'Every department.']}
          size={tall ? 91 : 88}
          align={tall ? 'center' : 'left'}
        />
        <Sub>7 departments + official 2027 calendar.</Sub>
        <div
          style={{ display: 'flex', gap: 13, marginTop: 46, justifyContent: tall ? 'center' : 'flex-start' }}
        >
          {departments.map((name, i) => {
            const color = c.courses[i % 6],
              at = 42 + i * 5;
            const pulse = (tween(f, at + 22, 20) - tween(f, at + 58, 22)) * (1 - swap);
            return (
              <div
                key={name}
                style={{
                  ...reveal(f, at),
                  fontWeight: 600,
                  fontSize: tall ? 34 : 30,
                  borderRadius: 16,
                  padding: '15px 18px',
                  color: app.ink,
                  background: color + '14',
                  borderBottom: '4px solid ' + color,
                  transform: `translateY(${22 * (1 - pop(f, at)) - 11 * pulse}px)`,
                }}
              >
                {name}
              </div>
            );
          })}
        </div>
        {!tall && (
          <div style={{ marginTop: 48 }}>
            <Verified />
          </div>
        )}
      </Copy>
      {pivot < 1 && (
        <PhoneMockup
          screen="routine"
          roll={-4 + 3 * pivot}
          tilt={10 - 4 * pivot}
          x={px - 202 * pivot}
          y={py + 48 * (1 - pop(f, 3))}
          width={(tall ? 489 : 423) * drift}
          opacity={tween(f, 0, 25) * (1 - pivot)}
          shineAt={18}
        />
      )}
      {tablet > 0 && (
        <PhoneMockup
          tablet
          screen="tablet"
          tilt={5 + 12 * (1 - pivot)}
          roll={-2 + swap * 4}
          x={px + 130 * (1 - pivot) - 193 * swap}
          y={py}
          width={(tall ? 952 : 843) * drift}
          opacity={tablet}
          shineAt={129}
        />
      )}
      {swap > 0 && (
        <PhoneMockup
          screen="holidays"
          width={(tall ? 481 : 415) * drift}
          tilt={-14 + 22 * swap}
          roll={-9 + 11 * swap}
          x={px + 275 * (1 - swap)}
          y={py + 46 * (1 - swap)}
          opacity={swap}
          shineAt={269}
        />
      )}
      {tall && (
        <div
          style={{
            position: 'absolute',
            top: 1711,
            left: 0,
            width: '100%',
            display: 'flex',
            justifyContent: 'center',
          }}
        >
          <Verified />
        </div>
      )}
    </>
  );
}
function Verified() {
  return (
    <Pill icon={BadgeCheck} at={264} green>
      OTA Auto-Updated • SHA-256 Verified
    </Pill>
  );
}
