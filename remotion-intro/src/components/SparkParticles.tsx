import React from "react";
import { interpolate } from "remotion";
import { BRAND_COLORS } from "../logoData";

export interface SparkBurstProps {
  frame: number;
  startFrame: number;
  originX: number;
  originY: number;
  count?: number;
  radius?: number;
  duration?: number;
  seed?: number;
  colors?: string[];
  size?: number;
  angleOffset?: number;
  spreadDeg?: number;
}

/** Deterministic pseudo-random helper so every frame renders identically. */
const det = (seed: number, i: number, salt: number): number => {
  const x = Math.sin(seed * 12.9898 + i * 78.233 + salt * 43.123) * 43758.5453;
  return x - Math.floor(x);
};

export const SparkBurst: React.FC<SparkBurstProps> = ({
  frame,
  startFrame,
  originX,
  originY,
  count = 8,
  radius = 120,
  duration = 20,
  seed = 7,
  colors = [BRAND_COLORS.yellow, BRAND_COLORS.white],
  size = 16,
  angleOffset = 0,
  spreadDeg = 360,
}) => {
  const local = frame - startFrame;
  if (local < 0 || local > duration) return null;

  const t = local / duration;
  const easeOut = 1 - Math.pow(1 - t, 3);

  return (
    <div style={{ position: "absolute", inset: 0, pointerEvents: "none", zIndex: 35 }}>
      {Array.from({ length: count }).map((_, i) => {
        const baseAngle =
          spreadDeg >= 360
            ? (i / count) * Math.PI * 2 + angleOffset
            : angleOffset +
              ((i / Math.max(1, count - 1)) - 0.5) * ((spreadDeg * Math.PI) / 180);
        const angleJitter = (det(seed, i, 1) - 0.5) * 0.28;
        const angle = baseAngle + angleJitter;
        const dist = radius * (0.55 + det(seed, i, 2) * 0.55) * easeOut;
        const px = originX + Math.cos(angle) * dist;
        const py = originY + Math.sin(angle) * dist;
        const s = size * (0.55 + det(seed, i, 3) * 0.65) * (1 - t * 0.72);
        const opacity = interpolate(t, [0, 0.15, 0.72, 1], [0, 1, 0.85, 0], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
        });
        const isDiamond = det(seed, i, 4) > 0.52;
        const color = colors[i % colors.length];

        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: px - s / 2,
              top: py - s / 2,
              width: s,
              height: s,
              borderRadius: isDiamond ? 2 : "50%",
              backgroundColor: color,
              opacity,
              transform: isDiamond ? `rotate(${45 + t * 90}deg)` : undefined,
            }}
          />
        );
      })}
    </div>
  );
};

interface MatraTrailProps {
  frame: number;
  startFrame: number;
  endFrame: number;
  /** Returns pencil tip X coordinate at a given frame. */
  getTipX: (f: number) => number;
  y: number;
}

/** Crisp trailing chalk micro-sparks left behind the pencil as it draws the matra. */
export const MatraTrail: React.FC<MatraTrailProps> = ({
  frame,
  startFrame,
  endFrame,
  getTipX,
  y,
}) => {
  const spawnFrames: number[] = [];
  for (let f = startFrame; f <= endFrame; f += 2) {
    spawnFrames.push(f);
  }

  return (
    <div style={{ position: "absolute", inset: 0, pointerEvents: "none", zIndex: 25 }}>
      {spawnFrames.map((sf, idx) => {
        const age = frame - sf;
        const life = 16;
        if (age < 0 || age > life) return null;
        const t = age / life;
        const sx = getTipX(sf) - 18 * t - det(19, idx, 1) * 14 * t;
        const vy = (det(19, idx, 2) - 0.6) * 110;
        const sy = y + vy * Math.pow(t, 0.85) + 45 * t * t;
        const sz = (10 + det(19, idx, 3) * 10) * (1 - t * 0.78);
        const opacity = interpolate(t, [0, 0.15, 1], [0.95, 0.8, 0], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
        });
        const color = idx % 3 === 0 ? BRAND_COLORS.yellow : BRAND_COLORS.white;

        return (
          <div
            key={sf}
            style={{
              position: "absolute",
              left: sx - sz / 2,
              top: sy - sz / 2,
              width: sz,
              height: sz,
              borderRadius: idx % 2 === 0 ? "50%" : 2,
              backgroundColor: color,
              opacity,
              transform: idx % 2 === 1 ? `rotate(${45 + t * 80}deg)` : undefined,
            }}
          />
        );
      })}
    </div>
  );
};

interface GlintStarProps {
  frame: number;
  startFrame: number;
  duration?: number;
  x: number;
  y: number;
  size?: number;
  color?: string;
}

/** Sharp 4-point motion-graphics glint star. */
export const GlintStar: React.FC<GlintStarProps> = ({
  frame,
  startFrame,
  duration = 22,
  x,
  y,
  size = 86,
  color = BRAND_COLORS.white,
}) => {
  const local = frame - startFrame;
  if (local < 0 || local > duration) return null;
  const t = local / duration;
  const scale = interpolate(t, [0, 0.35, 1], [0, 1.05, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  const rotate = interpolate(t, [0, 1], [-15, 55]);
  const opacity = interpolate(t, [0, 0.2, 0.7, 1], [0, 1, 0.9, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  return (
    <div
      style={{
        position: "absolute",
        left: x - size / 2,
        top: y - size / 2,
        width: size,
        height: size,
        transform: `scale(${scale}) rotate(${rotate}deg)`,
        opacity,
        pointerEvents: "none",
        zIndex: 45,
      }}
    >
      <svg viewBox="0 0 100 100" width={size} height={size}>
        <path
          d="M50 0 C53 38 62 47 100 50 C62 53 53 62 50 100 C47 62 38 53 0 50 C38 47 47 38 50 0 Z"
          fill={color}
        />
      </svg>
    </div>
  );
};
