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
import {
  BRAND_COLORS,
  LOGO_ELEMENTS,
  LOGO_HEIGHT,
  LOGO_WIDTH,
  PENCIL_REST_TIP,
} from "../logoData";
import { PencilVector } from "../components/PencilVector";
import { MatraTrail, SparkBurst } from "../components/SparkParticles";

interface AmraustIntroProps {
  variant?: "portrait" | "landscape";
}

const MATRA_DRAW_START = 16;
const MATRA_DRAW_END = 44;
const MATRA_START_X = 14;
const MATRA_END_X = 1018;
const MATRA_TIP_Y = 38;

const drawEase = Easing.bezier(0.32, 0.0, 0.22, 1.0);

/** Helper returning the exact master-canvas X of the pencil tip during Beat 2. */
const getMatraTipX = (f: number): number => {
  const progress = interpolate(f, [MATRA_DRAW_START, MATRA_DRAW_END], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: drawEase,
  });
  return MATRA_START_X + (MATRA_END_X - MATRA_START_X) * progress;
};

/** Smooth quadratic Bezier evaluation. */
const quadBezier = (p0: number, p1: number, p2: number, t: number): number => {
  const u = 1 - t;
  return u * u * p0 + 2 * u * t * p1 + t * t * p2;
};

/** Smooth cubic Bezier evaluation. */
const cubicBezier = (
  p0: number,
  p1: number,
  p2: number,
  p3: number,
  t: number
): number => {
  const u = 1 - t;
  return (
    u * u * u * p0 +
    3 * u * u * t * p1 +
    3 * u * t * t * p2 +
    t * t * t * p3
  );
};

export const AmraustIntro: React.FC<AmraustIntroProps> = ({ variant = "portrait" }) => {
  const frame = useCurrentFrame();
  const { fps, width, height } = useVideoConfig();

  const isPortrait = variant === "portrait";
  const targetLogoWidth = isPortrait ? 806 : 1120;
  const logoScale = targetLogoWidth / LOGO_WIDTH;

  // Subtle ambient background radial glow that settles smoothly to pure flat #0F7039
  const glowOpacity = interpolate(frame, [0, 35, 95, 130], [0.18, 0.36, 0.22, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  const glowScale = interpolate(frame, [0, 120], [0.75, 1.35], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.out(Easing.cubic),
  });

  // Gentle cinematic camera settle + tiny tactile punch on pencil landing (f61)
  const cameraSettle = interpolate(frame, [0, 118], [1.055, 1.0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.out(Easing.cubic),
  });
  const impactPunchY =
    frame >= 60 && frame <= 74
      ? interpolate(frame, [60, 62, 66, 74], [0, 12, -4, 0], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
        })
      : 0;

  // =========================================================
  // BEAT 1 / 2 / 3 — MASTER PENCIL KINEMATICS (TIP-PIVOTED)
  // =========================================================
  let pencilTipX: number = PENCIL_REST_TIP.x;
  let pencilTipY: number = PENCIL_REST_TIP.y;
  let pencilRotate = 0;
  let pencilScaleX = 1;
  let pencilScaleY = 1;
  let pencilOpacity = 1;
  let pencilShadow = 0;

  if (frame < MATRA_DRAW_START) {
    // Beat 1: Swoop-In along quadratic Bezier arc to exact left end of matra
    const t = interpolate(frame, [0, MATRA_DRAW_START], [0, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
      easing: Easing.bezier(0.18, 0.85, 0.32, 1.0),
    });
    pencilTipX = quadBezier(1180, 380, MATRA_START_X, t);
    pencilTipY = quadBezier(-360, -290, MATRA_TIP_Y, t);
    pencilRotate = interpolate(t, [0, 0.7, 1], [-42, -31, -27]);
    pencilScaleX = interpolate(t, [0, 1], [1.1, 1.0]);
    pencilScaleY = interpolate(t, [0, 1], [1.1, 1.0]);
    pencilOpacity = interpolate(frame, [0, 4], [0, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
    });
    pencilShadow = interpolate(t, [0, 0.85, 1], [0.9, 0.35, 0.08]);
  } else if (frame <= MATRA_DRAW_END) {
    // Beat 2: Sweep left-to-right drawing the matra bar with tactile writing sway
    const t = interpolate(frame, [MATRA_DRAW_START, MATRA_DRAW_END], [0, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
      easing: drawEase,
    });
    pencilTipX = getMatraTipX(frame);
    const bounce = Math.sin(t * Math.PI * 5) * 3.2;
    pencilTipY = MATRA_TIP_Y + bounce;
    pencilRotate = interpolate(t, [0, 0.5, 1], [-27, -21, -18]) + Math.sin(t * Math.PI * 4) * 2.5;
    pencilShadow = 0.06;
  } else if (frame < 61) {
    // Beat 3a: Vault gracefully off the matra end, whip upright, dive cleanly into 'a' slot
    const t = interpolate(frame, [MATRA_DRAW_END, 61], [0, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
      easing: Easing.bezier(0.32, 0.04, 0.62, 1.0),
    });
    // High parabolic arc peaking cleanly above logo, then dropping nearly vertically at the end
    pencilTipX = cubicBezier(MATRA_END_X, 1110, 1304, PENCIL_REST_TIP.x, t);
    pencilTipY = cubicBezier(MATRA_TIP_Y, -295, -90, PENCIL_REST_TIP.y, t);
    pencilRotate = interpolate(t, [0, 0.25, 0.62, 0.88, 1], [-18, -32, 11, -3, 0]);
    const stretch = interpolate(t, [0, 0.55, 0.82, 1], [1, 1.04, 1.09, 1.02]);
    pencilScaleY = stretch;
    pencilScaleX = 1 / Math.sqrt(stretch);
    pencilShadow = interpolate(t, [0, 0.45, 0.9, 1], [0.15, 0.85, 0.25, 0]);
  } else {
    // Beat 3b: Impact squash-and-stretch settle right inside exact resting position
    pencilTipX = PENCIL_REST_TIP.x;
    pencilTipY = PENCIL_REST_TIP.y;
    const impactSpring = spring({
      frame: frame - 61,
      fps,
      config: { damping: 12, stiffness: 260, mass: 0.55 },
    });
    const squashAmt = (1 - impactSpring) * 0.14;
    // Brief initial compression right at impact frame 61 -> 64 (sleek, never squished)
    const snapCompress = interpolate(frame, [61, 63, 68], [1, 0.94, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
    });
    pencilScaleY = Math.min(1, snapCompress) * (1 - squashAmt * 0.22);
    pencilScaleX = 1 / Math.max(0.92, pencilScaleY);
    pencilRotate =
      frame <= 76
        ? interpolate(frame, [61, 63, 67, 72, 76], [0, 1.8, -1.0, 0.3, 0], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
          })
        : 0;
  }

  // =========================================================
  // MATRA REVEAL CLIP (locked tightly to pencil tip X)
  // =========================================================
  const matraProgressX =
    frame < MATRA_DRAW_START
      ? -100
      : frame > MATRA_DRAW_END
      ? LOGO_ELEMENTS.matra.width + 60
      : getMatraTipX(frame) + 6;
  const matraTopPct = Math.max(0, Math.min(100, (matraProgressX / LOGO_ELEMENTS.matra.width) * 100));
  const matraBotPct = Math.max(
    0,
    Math.min(100, ((matraProgressX - 18) / LOGO_ELEMENTS.matra.width) * 100)
  );
  const matraClipPath =
    frame > MATRA_DRAW_END
      ? "none"
      : `polygon(0% 0%, ${matraTopPct}% 0%, ${matraBotPct}% 100%, 0% 100%)`;

  // Subtle glowing tip bead right on the leading matra stroke edge
  const matraGlowOpacity =
    frame >= MATRA_DRAW_START && frame <= MATRA_DRAW_END + 6
      ? interpolate(frame, [MATRA_DRAW_START, MATRA_DRAW_START + 3, MATRA_DRAW_END, MATRA_DRAW_END + 6], [0, 1, 1, 0], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
        })
      : 0;

  // =========================================================
  // BEAT 2 — UNFOLDING 'a', 'm', 'র' OUT FROM UNDER MATRA
  // =========================================================
  const letterDrop = (start: number) => {
    const s = spring({
      frame: frame - start,
      fps,
      config: { damping: 13, stiffness: 215, mass: 0.65 },
    });
    const ty = interpolate(s, [0, 1], [-268, 0]);
    const scaleY = interpolate(s, [0, 0.55, 1], [1.08, 1.03, 1.0]);
    const opacity = frame >= start ? 1 : 0;
    return { ty, scaleY, opacity };
  };

  const a1Drop = letterDrop(22);
  const mDrop = letterDrop(29);
  const roDrop = letterDrop(36);

  // 'dot_nukta' bounce with squash & stretch beneath 'র'
  const dotDropStart = 43;
  const dotSpring = spring({
    frame: frame - dotDropStart,
    fps,
    config: { damping: 10.5, stiffness: 245, mass: 0.58 },
  });
  const dotTy = interpolate(dotSpring, [0, 1], [-48, 0]);
  const dotBaseScale = interpolate(dotSpring, [0, 0.45, 1], [0.22, 1.0, 1.0]);
  const dotSquash =
    frame >= dotDropStart + 5 && frame <= dotDropStart + 20
      ? interpolate(
          frame,
          [dotDropStart + 5, dotDropStart + 8, dotDropStart + 12, dotDropStart + 16, dotDropStart + 20],
          [0, 0.22, -0.09, 0.04, 0],
          { extrapolateLeft: "clamp", extrapolateRight: "clamp" }
        )
      : 0;
  const dotOpacity = interpolate(frame, [dotDropStart, dotDropStart + 4], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  // =========================================================
  // BEAT 3 — 'a2_bowl' BLOOM + IMPACT RING
  // =========================================================
  const bowlStart = 58;
  const bowlSpring = spring({
    frame: frame - bowlStart,
    fps,
    config: { damping: 12.5, stiffness: 195, mass: 0.68 },
  });
  const bowlScale = interpolate(bowlSpring, [0, 1], [0.16, 1.0]);
  const bowlTx = interpolate(bowlSpring, [0, 1], [74, 0]);
  const bowlOpacity = interpolate(frame, [bowlStart, bowlStart + 3], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  const ringLocal = frame - 60;
  const ringProgress = interpolate(ringLocal, [0, 20], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.out(Easing.cubic),
  });
  const ringOpacity = interpolate(ringLocal, [0, 3, 20], [0, 0.9, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  const ringSize = 40 + ringProgress * 310;

  // =========================================================
  // BEAT 4 — KINETIC CASCADE OF 'u', 's', 't'
  // =========================================================
  const austCascade = (start: number, rotFrom: number) => {
    const s = spring({
      frame: frame - start,
      fps,
      config: { damping: 13.5, stiffness: 215, mass: 0.64 },
    });
    return {
      tx: interpolate(s, [0, 1], [-68, 0]),
      ty: interpolate(s, [0, 1], [24, 0]),
      scale: interpolate(s, [0, 1], [0.82, 1.0]),
      rotate: interpolate(s, [0, 1], [rotFrom, 0]),
      opacity: interpolate(frame, [start, start + 4], [0, 1], {
        extrapolateLeft: "clamp",
        extrapolateRight: "clamp",
      }),
    };
  };

  const uAnim = austCascade(63, -4);
  const sAnim = austCascade(68, -5);
  const tAnim = austCascade(73, -8);

  // =========================================================
  // BEAT 5 — MASKED WORDMARK SHEEN + TAGLINE RISE
  // =========================================================
  const sheenProgress = interpolate(frame, [95, 125], [-0.35, 1.35], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.inOut(Easing.cubic),
  });
  const sheenVisible = frame >= 95 && frame <= 125;

  const logoMaskUrl = `url(${staticFile("logo-mask.png")})`;

  // Subtle decorative guide baseline that appears only during matra draw & fades cleanly
  const guideOpacity = interpolate(frame, [10, 20, 48, 66], [0, 0.22, 0.14, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  return (
    <AbsoluteFill
      style={{
        backgroundColor: BRAND_COLORS.green,
        overflow: "hidden",
        alignItems: "center",
        justifyContent: "center",
      }}
    >
      {/* Ambient radial light pulse that fades cleanly back to flat #0F7039 */}
      <div
        style={{
          position: "absolute",
          width: isPortrait ? 1400 : 1900,
          height: isPortrait ? 1400 : 1400,
          borderRadius: "50%",
          background: `radial-gradient(circle, ${BRAND_COLORS.greenGlow} 0%, rgba(15, 112, 57, 0) 68%)`,
          opacity: glowOpacity,
          transform: `scale(${glowScale})`,
          pointerEvents: "none",
        }}
      />

      {/* Master logo stage (2066x388 logical units scaled cleanly to viewport) */}
      <div
        style={{
          position: "relative",
          width: LOGO_WIDTH,
          height: LOGO_HEIGHT,
          transform: `translateY(${impactPunchY}px) scale(${logoScale * cameraSettle})`,
          transformOrigin: "50% 50%",
        }}
      >
        {/* Subtle transient drafting line while drawing the matra */}
        <div
          style={{
            position: "absolute",
            left: 0,
            top: 320,
            width: LOGO_WIDTH,
            height: 4,
            borderRadius: 2,
            background:
              "linear-gradient(90deg, rgba(211,242,221,0) 0%, rgba(211,242,221,0.5) 20%, rgba(211,242,221,0.5) 80%, rgba(211,242,221,0) 100%)",
            opacity: guideOpacity,
            pointerEvents: "none",
          }}
        />

        {/* Expanding yellow impact ring under pencil landing tip */}
        {ringOpacity > 0.005 && (
          <div
            style={{
              position: "absolute",
              left: PENCIL_REST_TIP.x - ringSize / 2,
              top: PENCIL_REST_TIP.y - 6 - ringSize / 2,
              width: ringSize,
              height: ringSize,
              borderRadius: "50%",
              border: `${Math.max(3, 14 * (1 - ringProgress))}px solid ${BRAND_COLORS.yellow}`,
              opacity: ringOpacity,
              pointerEvents: "none",
              zIndex: 8,
            }}
          />
        )}

        {/* ===== UNIFIED MASK WINDOWS FOR a, m, র (top edge anchored at y=68 under matra) ===== */}
        {[
          { spec: LOGO_ELEMENTS.char_a1, anim: a1Drop },
          { spec: LOGO_ELEMENTS.char_m, anim: mDrop },
          { spec: LOGO_ELEMENTS.char_ro, anim: roDrop },
        ].map(({ spec, anim }) => (
          <div
            key={spec.id}
            style={{
              position: "absolute",
              left: spec.x - 10,
              top: spec.y, // 68 — exact tuck seam under matra bar
              width: spec.width + 20,
              height: spec.height + 55,
              overflow: "hidden",
              zIndex: 10,
            }}
          >
            <Img
              src={staticFile(spec.file)}
              style={{
                position: "absolute",
                left: 10,
                top: 0,
                width: spec.width,
                height: spec.height,
                opacity: anim.opacity,
                transformOrigin: "50% 0%",
                transform: `translateY(${anim.ty}px) scaleY(${anim.scaleY})`,
              }}
            />
          </div>
        ))}

        {/* Yellow nukta dot under র with bouncy squash-and-stretch */}
        <Img
          src={staticFile(LOGO_ELEMENTS.dot_nukta.file)}
          style={{
            position: "absolute",
            left: LOGO_ELEMENTS.dot_nukta.x,
            top: LOGO_ELEMENTS.dot_nukta.y,
            width: LOGO_ELEMENTS.dot_nukta.width,
            height: LOGO_ELEMENTS.dot_nukta.height,
            opacity: dotOpacity,
            transformOrigin: "50% 100%",
            transform: `translateY(${dotTy}px) scale(${
              dotBaseScale * (1 + dotSquash)
            }, ${dotBaseScale * (1 - dotSquash * 0.85)})`,
            zIndex: 9,
          }}
        />

        {/* Complete white ring bowl of 'a' in aust (behind pencil) */}
        <Img
          src={staticFile(LOGO_ELEMENTS.char_a2_bowl.file)}
          style={{
            position: "absolute",
            left: LOGO_ELEMENTS.char_a2_bowl.x,
            top: LOGO_ELEMENTS.char_a2_bowl.y,
            width: LOGO_ELEMENTS.char_a2_bowl.width,
            height: LOGO_ELEMENTS.char_a2_bowl.height,
            opacity: bowlOpacity,
            transformOrigin: "214px 127px",
            transform: `translateX(${bowlTx}px) scale(${bowlScale})`,
            zIndex: 14,
          }}
        />

        {/* Kinetic cascade: u, s, t */}
        {[
          { spec: LOGO_ELEMENTS.char_u, anim: uAnim },
          { spec: LOGO_ELEMENTS.char_s, anim: sAnim },
          { spec: LOGO_ELEMENTS.char_t, anim: tAnim },
        ].map(({ spec, anim }) => (
          <Img
            key={spec.id}
            src={staticFile(spec.file)}
            style={{
              position: "absolute",
              left: spec.x,
              top: spec.y,
              width: spec.width,
              height: spec.height,
              opacity: anim.opacity,
              transformOrigin: "20% 78%",
              transform: `translate(${anim.tx}px, ${anim.ty}px) rotate(${anim.rotate}deg) scale(${anim.scale})`,
              zIndex: 16,
            }}
          />
        ))}

        {/* Matra bar rendered above a/m/র so tuck seam is 100% invisible */}
        <div
          style={{
            position: "absolute",
            left: LOGO_ELEMENTS.matra.x,
            top: LOGO_ELEMENTS.matra.y,
            width: LOGO_ELEMENTS.matra.width,
            height: LOGO_ELEMENTS.matra.height,
            clipPath: matraClipPath,
            zIndex: 20,
          }}
        >
          <Img
            src={staticFile(LOGO_ELEMENTS.matra.file)}
            style={{
              width: LOGO_ELEMENTS.matra.width,
              height: LOGO_ELEMENTS.matra.height,
              display: "block",
            }}
          />
        </div>

        {/* Crisp yellow leading highlight right at the pencil tip on the matra */}
        {matraGlowOpacity > 0.01 && (
          <div
            style={{
              position: "absolute",
              left: getMatraTipX(frame) - 24,
              top: 6,
              width: 48,
              height: 58,
              borderRadius: "50%",
              background:
                "radial-gradient(circle, rgba(255,230,69,0.92) 0%, rgba(255,230,69,0) 72%)",
              opacity: matraGlowOpacity,
              zIndex: 22,
              pointerEvents: "none",
            }}
          />
        )}

        {/* Trailing chalk micro-sparks along the matra stroke */}
        <MatraTrail
          frame={frame}
          startFrame={MATRA_DRAW_START}
          endFrame={MATRA_DRAW_END}
          getTipX={getMatraTipX}
          y={MATRA_TIP_Y}
        />

        {/* Touch-down spark burst when pencil hits start of matra */}
        <SparkBurst
          frame={frame}
          startFrame={MATRA_DRAW_START}
          originX={MATRA_START_X}
          originY={MATRA_TIP_Y}
          count={5}
          radius={82}
          duration={14}
          seed={3}
          size={14}
          angleOffset={Math.PI}
          spreadDeg={150}
        />

        {/* Impact spark burst when pencil slams into 'aust' */}
        <SparkBurst
          frame={frame}
          startFrame={60}
          originX={PENCIL_REST_TIP.x}
          originY={PENCIL_REST_TIP.y - 6}
          count={10}
          radius={165}
          duration={20}
          seed={11}
          size={18}
        />

        {/* Hero Vector Pencil (foreground, exact graphite tip pivot) */}
        <PencilVector
          tipX={pencilTipX}
          tipY={pencilTipY}
          rotateDeg={pencilRotate}
          scaleX={pencilScaleX}
          scaleY={pencilScaleY}
          opacity={pencilOpacity}
          shadowStrength={pencilShadow}
          zIndex={30}
        />

        {/* Masked diagonal sheen sweeping exclusively across the assembled logo */}
        {sheenVisible && (
          <div
            style={{
              position: "absolute",
              inset: 0,
              pointerEvents: "none",
              zIndex: 40,
              WebkitMaskImage: logoMaskUrl,
              maskImage: logoMaskUrl,
              WebkitMaskSize: `${LOGO_WIDTH}px ${LOGO_HEIGHT}px`,
              maskSize: `${LOGO_WIDTH}px ${LOGO_HEIGHT}px`,
              WebkitMaskRepeat: "no-repeat",
              maskRepeat: "no-repeat",
            }}
          >
            <div
              style={{
                position: "absolute",
                top: -80,
                left: sheenProgress * LOGO_WIDTH - 220,
                width: 440,
                height: LOGO_HEIGHT + 160,
                background:
                  "linear-gradient(108deg, rgba(255,255,255,0) 20%, rgba(255,255,255,0.68) 48%, rgba(255,230,69,0.45) 58%, rgba(255,255,255,0) 80%)",
                transform: "skewX(-18deg)",
              }}
            />
          </div>
        )}
      </div>

      {/* Subtle corner debug safety: keep props referenced */}
      <div style={{ display: "none" }}>{`${width}x${height}`}</div>
    </AbsoluteFill>
  );
};
