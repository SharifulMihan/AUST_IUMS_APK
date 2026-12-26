import React from "react";
import { BRAND_COLORS, LOGO_ELEMENTS } from "../logoData";

interface PencilVectorProps {
  /** Tip position X in master logo coordinates (2066x388). */
  tipX: number;
  /** Tip position Y in master logo coordinates (2066x388). */
  tipY: number;
  /** Rotation in degrees around the graphite tip. */
  rotateDeg?: number;
  scaleX?: number;
  scaleY?: number;
  opacity?: number;
  zIndex?: number;
  /** Optional subtle shadow for airborne frames (0..1). */
  shadowStrength?: number;
}

/**
 * Isolated vector pencil extracted directly from assets/app-icon/app-icon.svg.
 * Positioned and rotated around its exact graphite tip (50% 100%) so drawing
 * and landing contacts are mathematically drift-free.
 */
export const PencilVector: React.FC<PencilVectorProps> = ({
  tipX,
  tipY,
  rotateDeg = 0,
  scaleX = 1,
  scaleY = 1,
  opacity = 1,
  zIndex = 30,
  shadowStrength = 0,
}) => {
  const { width, height } = LOGO_ELEMENTS.pencil;

  return (
    <div
      style={{
        position: "absolute",
        left: tipX - width / 2,
        top: tipY - height,
        width,
        height,
        transformOrigin: "50% 100%",
        transform: `rotate(${rotateDeg}deg) scale(${scaleX}, ${scaleY})`,
        opacity,
        zIndex,
        filter:
          shadowStrength > 0.01
            ? `drop-shadow(0px ${Math.round(14 * shadowStrength)}px ${Math.round(
                22 * shadowStrength
              )}px rgba(0, 0, 0, ${0.28 * shadowStrength}))`
            : undefined,
        pointerEvents: "none",
      }}
    >
      <svg
        xmlns="http://www.w3.org/2000/svg"
        viewBox="44 -51.5 17.5 66.7"
        width={width}
        height={height}
        style={{ display: "block", overflow: "visible" }}
      >
        <path
          d="M44 -45Q44 -51.500 50.5 -51.500H55.0Q61.5 -51.500 61.5 -45V-9H44Z"
          fill={BRAND_COLORS.yellow}
        />
        <path
          d="M55.2 -51.500H55.0Q61.5 -51.500 61.5 -45V-9H55.2Z"
          fill={BRAND_COLORS.yellowShade}
        />
        <rect x="44" y="-41.5" width="17.5" height="4.6" rx="0" fill={BRAND_COLORS.white} />
        <path
          d="M44 -9.500Q46.9 -13 49.8 -9.500Q52.75 -13 55.7 -9.500Q58.6 -13 61.5 -9.500L52.75 15.200Z"
          fill={BRAND_COLORS.white}
        />
        <path d="M49.7 6.600H55.8L52.75 15.200Z" fill={BRAND_COLORS.tipDark} />
      </svg>
    </div>
  );
};
