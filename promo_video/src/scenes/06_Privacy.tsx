import { Img } from 'remotion';
import {
  Fingerprint,
  Wallet,
  Globe,
  Contact,
  Download,
  TabletSmartphone,
  Flag,
  LockKeyhole,
} from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Pill } from '../components/Callouts';
import { Copy, KineticText } from '../components/KineticText';
import { PhoneMockup } from '../components/PhoneMockup';
import { app, source, shadow, type Screen } from '../theme';
import { pop, smooth, tween, useStage } from '../motion';

const features = [
  [Wallet, 'Payments & Fees'],
  [Globe, 'In-App IUMS Portal'],
  [Contact, 'Student Profile'],
  [Flag, 'Club announcements'],
  [Download, 'Built-in App Updates'],
  [TabletSmartphone, 'Phone & Tablet Ready'],
] as const;
export function Privacy() {
  const { f, tall } = useStage();
  const pinFrames: Screen[] = ['pin', 'pin1', 'pin2', 'pin3', 'pin4'];
  const count = [72, 88, 104, 120].filter((at) => f >= at).length;
  const show = tween(f, 140, 29, smooth),
    tab = tween(f, 300, 31, smooth);
  const p = tween(f, 124, 40);
  const clubs = tween(f, 405, 33, smooth);
  const fx = tall ? 540 : 475,
    fy = tall ? 909 : 541;
  const depth = 1 + (0.02 * f) / 540;
  return (
    <>
      <AmbientBackdrop side={-1} />
      <Copy x={tall ? 32 : 867} width={tall ? 1016 : 1021} y={tall ? 130 : 240} centered={tall}>
        <KineticText
          size={tall ? 83 : 86}
          lines={['Private by default.', 'Complete by design.']}
          align={tall ? 'center' : 'left'}
        />
        {!tall && (
          <div style={{ marginTop: 62 }}>
            <Features />
          </div>
        )}
      </Copy>
      <PhoneMockup
        screen={f < 300 ? pinFrames[count] : f < 405 ? 'results' : 'more'}
        next={f < 300 ? 'results' : f < 405 ? 'more' : 'clubs'}
        mix={f < 300 ? show : f < 405 ? tab : clubs}
        tilt={10 - 9 * show - 7 * tab}
        roll={-3 + 4 * show - 3 * tab + 4 * clubs}
        pitch={3 - 3 * pop(f, 6)}
        x={fx}
        y={fy + 48 * (1 - pop(f, 4))}
        width={(tall ? 455 : 422) * depth}
        shineAt={149}
      >
        {f < 140 && (
          <div
            style={{
              position: 'absolute',
              inset: 0,
              background: '#ffffff58',
              backdropFilter: 'blur(14px)',
              opacity: 1 - tween(f, 17, 32),
            }}
          />
        )}
      </PhoneMockup>
      {tall && (
        <div style={{ position: 'absolute', width: 992, left: 44, top: 1470 }}>
          <Features />
        </div>
      )}
      {f < 189 && (
        <div
          style={{
            position: 'absolute',
            left: fx + (tall ? 225 : 213),
            top: fy - 15,
            transform: 'translate(-50%,-50%)',
            opacity: 1 - tween(f, 142, 37),
          }}
        >
          <div
            style={{
              position: 'absolute',
              inset: 0,
              border: '4px solid ' + app.fill,
              borderRadius: '50%',
              transform: `scale(${1 + p})`,
              opacity: tween(f, 32, 20) * (1 - p),
            }}
          />
          <div
            style={{
              background: app.fill,
              borderRadius: '50%',
              padding: 19,
              display: 'flex',
              transform: `scale(${pop(f, 32)})`,
            }}
          >
            <Fingerprint color="white" size={62} />
          </div>
        </div>
      )}
    </>
  );
}
// Exact crop of Flutter's summary card in the 975 × 2110 Results capture.
function GradeDetail() {
  const { f } = useStage();
  const p = pop(f, 150, 20);
  return (
    <div
      style={{
        width: 665,
        height: 251,
        position: 'relative',
        overflow: 'hidden',
        borderRadius: 45,
        boxShadow: shadow,
        opacity: tween(f, 150, 24),
        transform: `translateY(${24 * (1 - p)}px) scale(${0.88 + 0.12 * p})`,
      }}
    >
      <Img src={source('results')} style={{ width: 741, position: 'absolute', top: -140.6, left: -38 }} />
    </div>
  );
}

function Features() {
  const { f, tall } = useStage();
  return (
    <div
      style={{ display: 'flex', flexWrap: 'wrap', gap: 18, justifyContent: tall ? 'center' : 'flex-start' }}
    >
      {f < 300 ? (
        <div style={{ opacity: 1 - tween(f, 265, 32) }}>
          {f < 150 ? (
            <div style={{ opacity: 1 - tween(f, 131, 18) }}>
              <Pill icon={LockKeyhole} at={34} green>
                CGPA Protected
              </Pill>
            </div>
          ) : (
            <GradeDetail />
          )}
        </div>
      ) : (
        features.map(([icon, label], i) => (
          <Pill
            key={label}
            icon={icon}
            at={316 + i * 5}
            green={i === 3 && f >= 405}
            style={{ fontSize: tall ? 32 : 31 }}
          >
            {label}
          </Pill>
        ))
      )}
    </div>
  );
}
