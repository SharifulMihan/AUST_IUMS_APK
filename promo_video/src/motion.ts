import { Easing, spring, useCurrentFrame, useVideoConfig } from 'remotion';
import type { CSSProperties } from 'react';

export const fps = 60;
export const ease = Easing.bezier(0.22, 1, 0.36, 1);
export const smooth = Easing.bezier(0.65, 0, 0.25, 1);
export const clamp = (x: number) => Math.min(1, Math.max(0, x));
export function tween(frame: number, at: number, length = 38, curve = ease) {
  return curve(clamp((frame - at) / length));
}
export function pop(frame: number, at = 0, damping = 19, stiffness = 154) {
  return spring({ fps, frame: frame - at, config: { mass: 0.94, damping, stiffness } });
}
export function reveal(f: number, at = 0, y = 24): CSSProperties {
  const p = pop(f, at);
  const alpha = tween(f, at, 24);
  return {
    opacity: alpha,
    transform: `translateY(${y * (1 - p)}px)`,
    filter: alpha < 1 ? `blur(${4 * (1 - alpha)}px)` : undefined,
  };
}
export const useStage = () => {
  const { width: w, height: h, id } = useVideoConfig();
  const f = useCurrentFrame();
  return { f, w, h, extended: id.endsWith('-90s'), tall: h > w };
};
export const center = (x: number, y: number, transform = ''): CSSProperties => ({
  position: 'absolute',
  left: x,
  top: y,
  transform: `translate(-50%,-50%) ${transform}`,
});
