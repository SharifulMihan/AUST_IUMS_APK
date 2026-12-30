import { AbsoluteFill } from 'remotion';
import {
  TransitionSeries,
  linearTiming,
  type TransitionPresentationComponentProps,
} from '@remotion/transitions';
import { app, body } from './theme';
import { ClubAlert, GradeLock } from './scenes/AlertsAndPrivacy';
import { smooth, useStage } from './motion';
import { Problem } from './scenes/01_Problem';
import { Brand } from './scenes/02_Brand';
import { Access } from './scenes/03_Access';
import { Routine } from './scenes/04_Routine';
import { Together } from './scenes/05_Together';
import { Privacy } from './scenes/06_Privacy';
import { Outro } from './scenes/07_Outro';
import { ColdOpen } from './scenes/ColdOpen';
import { SectionQuiz } from './scenes/SectionQuiz';
import { Fees } from './scenes/Fees';
import { Timetables } from './scenes/Timetables';
import { ClubLife } from './scenes/ClubLife';
import { Notices } from './scenes/Notices';

type Move = { kind: 'iris' | 'dissolve' | 'slide' | 'wipe' };
function Join({
  children,
  presentationProgress: p,
  presentationDirection,
  passedProps: { kind },
}: TransitionPresentationComponentProps<Move>) {
  const incoming = presentationDirection === 'entering';
  if (kind === 'slide')
    return (
      <AbsoluteFill
        style={{ overflow: 'hidden', transform: `translateX(${100 * ((incoming ? 1 : 0) - p)}%)` }}
      >
        {children}
      </AbsoluteFill>
    );
  if (kind === 'dissolve')
    return (
      <AbsoluteFill
        style={{
          opacity: incoming ? p : 1 - p * p,
          filter: p > 0 && p < 1 ? `blur(${Math.sin(p * Math.PI) * 6}px)` : undefined,
          transform: `scale(${incoming ? 1.035 - 0.035 * p : 1 + 0.045 * p})`,
        }}
      >
        {children}
      </AbsoluteFill>
    );
  if (!incoming) return <AbsoluteFill>{children}</AbsoluteFill>;
  const edge = 115 * p;
  return (
    <AbsoluteFill
      style={{
        clipPath:
          kind === 'iris'
            ? `circle(${p * 72}% at 50% 50%)`
            : `polygon(0 0,${edge}% 0,${edge - 15}% 100%,0 100%)`,
      }}
    >
      {children}
    </AbsoluteFill>
  );
}
// Each outgoing scene supplies its own transition handle. Incoming local frame
// zero is always the cut frame, including during overlaps.
const overview = [
  [Problem, 480, 'iris', 22],
  [Brand, 300, 'dissolve', 28],
  [Access, 420, 'slide', 33],
  [Routine, 480, 'dissolve', 28],
  [Together, 600, 'slide', 33],
  [Privacy, 540, 'wipe', 35],
  [Outro, 420, 'wipe', 0],
] as const;
// Seconds per beat are authored separately so holds can grow without stretching motion.
const community = [
  [ColdOpen, 10, 6, 'iris', 22],
  [Brand, 4, 3.5, 'dissolve', 24],
  [SectionQuiz, 19, 12, 'wipe', 26],
  [Fees, 11, 6.5, 'slide', 28],
  [Timetables, 11, 5, 'dissolve', 24],
  [ClubLife, 14, 8, 'slide', 29],
  [ClubAlert, 5, 3, 'dissolve', 24],
  [Notices, 6, 3, 'wipe', 26],
  [GradeLock, 6, 4, 'wipe', 27],
  [Outro, 4, 3, 'wipe', 0],
] as const;
export const duration = (extended: boolean) =>
  community.reduce((n, row) => n + row[extended ? 1 : 2] * 60, 0);
export function AustIumsPromo({ edition = 'community' }: { edition?: string }) {
  const { extended } = useStage();
  const timeline =
    edition === 'overview' && !extended
      ? overview
      : community.map(
          ([scene, long, short, join, handle]) =>
            [scene, 60 * (extended ? long : short), join, handle] as const,
        );
  return (
    <AbsoluteFill
      style={{
        background: app.canvas,
        fontFamily: body,
        color: app.ink,
        fontVariantNumeric: 'tabular-nums',
        overflow: 'hidden',
      }}
    >
      <TransitionSeries>
        {timeline.flatMap(([Scene, frames, kind, handle], index) => [
          <TransitionSeries.Sequence key={index} durationInFrames={frames + handle} name={Scene.name}>
            <Scene />
          </TransitionSeries.Sequence>,
          ...(handle
            ? [
                <TransitionSeries.Transition
                  key={'join' + index}
                  timing={linearTiming({ durationInFrames: handle, easing: smooth })}
                  presentation={{ component: Join, props: { kind } }}
                />,
              ]
            : []),
        ])}
      </TransitionSeries>
    </AbsoluteFill>
  );
}
