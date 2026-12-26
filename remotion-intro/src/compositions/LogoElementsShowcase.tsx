import React from "react";
import {
  AbsoluteFill,
  Easing,
  Img,
  interpolate,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import { BRAND_COLORS, LOGO_ELEMENT_LIST } from "../logoData";

/**
 * Interactive inspection composition showing all 10 separated elements
 * in a clean labeled exploded grid on Amraust green (#0F7039).
 */
export const LogoElementsShowcase: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const headerOpacity = interpolate(frame, [0, 18], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.out(Easing.cubic),
  });

  return (
    <AbsoluteFill
      style={{
        backgroundColor: BRAND_COLORS.green,
        padding: "56px 64px",
        fontFamily: "'Segoe UI', system-ui, sans-serif",
        display: "flex",
        flexDirection: "column",
      }}
    >
      <div
        style={{
          opacity: headerOpacity,
          display: "flex",
          justifyContent: "space-between",
          alignItems: "baseline",
          marginBottom: 36,
        }}
      >
        <div style={{ color: BRAND_COLORS.white, fontSize: 42, fontWeight: 700 }}>
          Amraust Logo — 10 Separated Elements
        </div>
        <div style={{ color: BRAND_COLORS.tagline, fontSize: 22, fontWeight: 500 }}>
          Master Canvas: 2066 × 388 px
        </div>
      </div>

      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(5, 1fr)",
          gridTemplateRows: "repeat(2, 1fr)",
          gap: 28,
          flex: 1,
        }}
      >
        {LOGO_ELEMENT_LIST.map((el, idx) => {
          const s = spring({
            frame: frame - (6 + idx * 4),
            fps,
            config: { damping: 14, stiffness: 180, mass: 0.7 },
          });
          const ty = interpolate(s, [0, 1], [34, 0]);
          const scale = interpolate(s, [0, 1], [0.88, 1]);
          const opacity = interpolate(frame, [6 + idx * 4, 12 + idx * 4], [0, 1], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
          });

          return (
            <div
              key={el.id}
              style={{
                backgroundColor: "rgba(0, 0, 0, 0.16)",
                border: "1.5px solid rgba(211, 242, 221, 0.28)",
                borderRadius: 22,
                padding: 24,
                display: "flex",
                flexDirection: "column",
                justifyContent: "space-between",
                opacity,
                transform: `translateY(${ty}px) scale(${scale})`,
              }}
            >
              <div
                style={{
                  flex: 1,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  overflow: "hidden",
                }}
              >
                <Img
                  src={staticFile(el.svgFile ?? el.file)}
                  style={{
                    maxWidth: "88%",
                    maxHeight: "88%",
                    objectFit: "contain",
                  }}
                />
              </div>
              <div style={{ marginTop: 14 }}>
                <div style={{ color: BRAND_COLORS.white, fontSize: 22, fontWeight: 700 }}>
                  {idx + 1}. {el.id}
                </div>
                <div style={{ color: BRAND_COLORS.tagline, fontSize: 16, marginTop: 4 }}>
                  {el.width}×{el.height} @ ({el.x}, {el.y})
                </div>
              </div>
            </div>
          );
        })}
      </div>
    </AbsoluteFill>
  );
};
