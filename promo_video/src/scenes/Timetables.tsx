import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Crop, Detail, Device, Head, Target } from '../components/Story';
import { app, campaign } from '../theme';
import { pop, useStage } from '../motion';

export function Timetables() {
  const { f, extended } = useStage();
  const [cse, eee, menu, lab] = extended ? [208, 318, 400, 505] : [86, 136, 175, 225];
  return (
    <>
      <AmbientBackdrop />
      <Head
        lines={['Lab in progress.', 'Room 7B06.']}
        size={95}
        sub="Your daily routine shows what’s on now."
        until={cse + 9}
      />
      <Device
        pages={[
          [0, 'routine'],
          [cse, 'cse'],
          [eee, 'eee'],
          [menu, 'semester'],
          [lab, 'eee31'],
        ]}
      >
        <Target at={eee - 7} x={230} y={89} />
        <Target at={menu - 11} x={101} y={230} />
        <Target at={lab - 8} x={66} y={667} />
      </Device>
      <Detail at={42} until={cse + 8}>
        <Crop screen="routine" rect={[8, 254, 374, 135]} width={841} />
      </Detail>
      <Head
        lines={['Club meeting', 'Monday at 10?']}
        at={cse + 9}
        y={153}
        size={95}
        sub="CRs, SRs and club coordinators can check every semester across 7 departments."
      />
      <Detail at={cse + 20} y={768}>
        <div style={{ display: 'flex', gap: 12 }}>
          {['BBA', 'CE', 'CSE', 'EEE', 'IPE', 'ME', 'TE'].map((d, i) => {
            const active = d === (f < eee + 12 ? 'CSE' : 'EEE');
            const color = campaign.courses[i % 6];
            return (
              <div
                key={d}
                style={{
                  fontSize: 31,
                  textAlign: 'center',
                  padding: '20px 0',
                  width: 109,
                  background: active ? app.fill : color + '13',
                  borderBottom: `4px solid ${active ? app.yellow : color}`,
                  borderRadius: 20,
                  color: active ? 'white' : app.ink,
                  fontWeight: 600,
                  transform: `scale(${pop(f, cse + 10 + i * 4)})`,
                }}
              >
                {d}
              </div>
            );
          })}
        </div>
        <div style={{ marginTop: 32, fontSize: 40, fontWeight: 500, textAlign: 'center', color: app.action }}>
          {f < eee + 12
            ? 'CSE 2.1   ·   Section B'
            : f < lab + 13
              ? 'EEE 1.1   ·   Section A'
              : 'EEE 3.1   ·   A1 has lab until 10:30 AM.'}
        </div>
      </Detail>
    </>
  );
}
