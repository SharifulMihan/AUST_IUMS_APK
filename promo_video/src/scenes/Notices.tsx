import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Alert, Detail, Device, Head } from '../components/Story';
import { app } from '../theme';
import { reveal, useStage } from '../motion';
import { Radio } from 'lucide-react';
export function Notices() {
  const { f, extended } = useStage();
  const open = extended ? 205 : 110;
  return (
    <>
      <AmbientBackdrop />
      <Head
        lines={['AUST notices,', 'as they arrive.']}
        size={99}
        sub="Get live updates without refreshing aust.edu/notice."
      />
      <Device
        pages={[
          [0, 'before'],
          [65, 'after'],
          [open, 'alerts'],
        ]}
      />
      <Detail at={42} y={721}>
        <Alert
          title="Official AUST Notice"
          body="Fall 2026 Semester Final Examination Routine (Draft)"
          at={42}
        />
        <div
          style={{
            ...reveal(f, 67),
            marginTop: 29,
            display: 'flex',
            gap: 15,
            alignItems: 'center',
            fontSize: 32,
            fontWeight: 600,
            color: app.fill,
          }}
        >
          <Radio size={40} /> {f < open + 10 ? 'New on the notice board' : 'Saved in Notifications'}
        </div>
      </Detail>
    </>
  );
}
