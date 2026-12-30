import { KeyRound, ShieldCheck, RefreshCw } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Pill } from '../components/Callouts';
import { Copy, KineticText } from '../components/KineticText';
import { PhoneMockup } from '../components/PhoneMockup';
import { pop, smooth, tween, useStage } from '../motion';

export function Access() {
  const { tall, f } = useStage();
  const rise = pop(f, 3, 22, 121),
    mix = tween(f, 161, 40, smooth);
  const zoom = tween(f, 200, 64, smooth) - tween(f, 294, 81, smooth);
  return (
    <>
      <AmbientBackdrop />
      <Copy x={tall ? 40 : 155} y={tall ? 122 : 211} width={tall ? 1000 : 980} centered={tall}>
        <KineticText
          size={tall ? 96 : 112}
          lines={['Opens instantly.', 'Even offline.']}
          align={tall ? 'center' : 'left'}
        />
      </Copy>
      <PhoneMockup
        x={tall ? 540 : 1413}
        y={(tall ? 940 : 537) + 195 * (1 - rise)}
        width={(tall ? 480 : 424) * (1 + (0.022 * f) / 420 + 0.038 * zoom)}
        opacity={tween(f, 0, 32)}
        screen="login"
        next="home"
        mix={mix}
        tilt={-13 + 8 * mix}
        pitch={7 * (1 - rise)}
        roll={3 - 5 * mix}
        shineAt={188}
      />
      <div
        style={{
          position: 'absolute',
          left: tall ? 44 : 161,
          top: tall ? 1530 : 553,
          width: tall ? 992 : 820,
          display: 'flex',
          flexWrap: 'wrap',
          gap: tall ? 20 : 22,
          justifyContent: tall ? 'center' : 'flex-start',
        }}
      >
        <Pill icon={KeyRound} at={74} green>
          Stay Signed In
        </Pill>
        <Pill icon={ShieldCheck} at={185}>
          Encrypted Offline Cache
        </Pill>
        <Pill icon={RefreshCw} at={264}>
          24h Smart Auto-Sync
        </Pill>
      </div>
    </>
  );
}
