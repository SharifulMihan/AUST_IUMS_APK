import { AbsoluteFill, Sequence } from 'remotion';
import { AmraustIntro } from '../components/AmraustIntro';
import { Grain } from '../components/AmbientBackdrop';
import { app, title } from '../theme';
import { center, reveal, tween, useStage } from '../motion';

export function Brand() {
  const { f, tall, w, h } = useStage();
  const settle = tween(f, 112, 56);
  return (
    <AbsoluteFill style={{ background: app.fill }}>
      <AbsoluteFill style={{ transform: `scale(${1 + (0.023 * f) / 300})` }}>
        <Sequence from={15}>
          <AmraustIntro variant={tall ? 'portrait' : 'landscape'} />
        </Sequence>
        <Grain />
      </AbsoluteFill>
      <div style={{ ...center(w / 2, h / 2 + (tall ? 158 : 159)), textAlign: 'center', width: '100%' }}>
        <div
          style={{
            margin: '0 auto 38px',
            width: 146 * settle,
            height: 7,
            borderRadius: 8,
            background: app.yellow,
          }}
        />
        <div
          style={{
            ...reveal(f, 119),
            fontSize: tall ? 45 : 51,
            fontFamily: title,
            fontWeight: 600,
            color: 'white',
            letterSpacing: 8 - 7.5 * settle,
          }}
        >
          Your entire semester. One calm app.
        </div>
      </div>
    </AbsoluteFill>
  );
}
