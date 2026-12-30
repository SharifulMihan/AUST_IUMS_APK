import { AbsoluteFill } from 'remotion';
import { app, campaign as c } from '../theme';
import { useStage } from '../motion';

export const Grain = () => (
  <AbsoluteFill
    style={{
      opacity: 0.02,
      backgroundImage:
        "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='5' height='5'%3E%3Ccircle cx='2' cy='2' r='1' fill='%23002518'/%3E%3C/svg%3E\")",
    }}
  />
);

export function AmbientBackdrop({
  side = 1,
  mode = 'light',
}: {
  side?: 1 | -1;
  mode?: 'light' | 'rush' | 'executive';
}) {
  const { tall, f, w, h } = useStage();
  const dark = mode === 'executive',
    rush = mode === 'rush';
  const dx = Math.sin(f / 170) * 2.4;
  const x = tall ? 50 : 50 + side * 26;
  const y = tall ? 67 : 51;
  return (
    <AbsoluteFill
      style={{ overflow: 'hidden', background: dark ? c.executive : rush ? c.canvas : app.canvas }}
    >
      <AbsoluteFill
        style={{
          background: dark
            ? `radial-gradient(ellipse at ${x + dx}% ${y}%, ${c.glow}38, transparent 52%), radial-gradient(circle at 8% 30%, ${c.sky}18, transparent 48%)`
            : `radial-gradient(ellipse at ${x + dx}% ${y}%, ${rush ? '#dceae9' : app.tint} 0%,transparent 65%)`,
        }}
      />
      {/* Oversized handwriting loop follows the pencil motif of the app icon. */}
      <svg
        viewBox="0 0 1200 1000"
        style={{
          position: 'absolute',
          left: (w * x) / 100,
          top: (h * y) / 100,
          width: tall ? 1480 : 1410,
          transform: `translate(-50%,-50%) scaleX(${side}) rotate(${dx - 8}deg)`,
          overflow: 'visible',
        }}
      >
        <path
          d="M-150 1010 C200 920 1100 470 985 210 C851 -95 204 378 234 662 S1104 800 1580 174"
          fill="none"
          stroke={dark ? c.mint : rush ? '#fff' : '#a3d9b8'}
          strokeWidth={dark ? 72 : 83}
          opacity={dark ? 0.059 : rush ? 0.55 : 0.22}
          strokeLinecap="round"
        />
      </svg>
      {rush && <AbsoluteFill style={{ background: '#daecff', opacity: (0.2 * f) / 480 }} />}
      <Grain />
    </AbsoluteFill>
  );
}
