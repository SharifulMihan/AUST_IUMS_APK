import { Bell } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Alert, Detail, Device, Head, Crop } from '../components/Story';
import { app, shadow, title } from '../theme';
import { pop, tween, useStage } from '../motion';

function useFeeTimes() {
  const { extended } = useStage();
  return extended ? [181, 318, 462] : [110, 184, 262];
}
function ReminderSteps() {
  const { f } = useStage();
  const [three, one] = useFeeTimes();
  const current = f < three ? 0 : f < one ? 1 : 2;
  const days = [7, 3, 1][current];
  const start = [39, three, one][current];
  return (
    <div style={{ display: 'grid', gap: 30 }}>
      <div style={{ display: 'flex', gap: 20 }}>
        {[7, 3, 1].map((d, i) => {
          const active = current === i;
          const enter = pop(f, 26 + i * 5);
          return (
            <div
              key={d}
              style={{
                flex: 1,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                gap: 12,
                height: 126,
                borderRadius: 27,
                boxShadow: shadow,
                background: active ? app.yellow : 'white',
                color: active ? app.ink : app.muted,
                fontSize: 30,
                fontWeight: 500,
                transform: `scale(${enter * (1 + (active ? 0.05 * (1 - pop(f, start)) : 0))})`,
              }}
            >
              <span style={{ fontSize: 66, fontFamily: title, fontWeight: 800 }}>{d}</span>
              {i === 2 ? 'day' : 'days'}
              {active && (
                <Bell
                  size={28}
                  strokeWidth={2.5}
                  style={{
                    transform: `rotate(${12 * Math.sin((f - start) / 2) * (1 - tween(f, start, 40))}deg)`,
                  }}
                />
              )}
            </div>
          );
        })}
      </div>
      <Alert
        at={start}
        title={days === 1 ? 'Payment due tomorrow' : `Payment due in ${days} days`}
        body="Check Payments for your latest balance."
      />
    </div>
  );
}

export function Fees() {
  const [three, one, list] = useFeeTimes();
  return (
    <>
      <AmbientBackdrop side={-1} />
      <Head
        left
        size={86}
        lines={['Tuition & transport', 'fee alerts.']}
        sub="Get notified 7, 3 and 1 day before each deadline."
        until={list + 7}
      />
      <Head
        left
        size={93}
        at={list + 7}
        lines={['Check both', 'deadlines.']}
        sub="See what you owe. Pay on the IUMS website."
      />
      <Device
        left
        pages={[
          [0, 'seven'],
          [three - 11, 'three'],
          [one - 11, 'one'],
          [list, 'fees'],
        ]}
      />
      <Detail left at={23} until={list + 9} y={764} ty={1652}>
        <ReminderSteps />
      </Detail>
      <Detail left at={list + 21} y={752} ty={1650}>
        <Crop screen="fees" rect={[10, 443, 370, 199]} width={735} r={17} />
      </Detail>
    </>
  );
}
