import { BellRing, Fingerprint, LockKeyhole } from 'lucide-react';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Alert, Crop, Detail, Device, Head } from '../components/Story';
import { app } from '../theme';
import { pop, tween, useStage } from '../motion';

export function ClubAlert() {
  const { extended, f } = useStage();
  const open = extended ? 137 : 76;
  return (
    <>
      <AmbientBackdrop />
      <Head
        lines={['Club announcements,', 'as they happen.']}
        size={78}
        sub="Get a notification when a club you follow posts."
      />
      <Device
        pages={[
          [0, 'pic'],
          [open, 'alerts'],
        ]}
      />
      <Detail at={26} y={744} ty={1638}>
        <div
          style={{
            display: 'grid',
            justifyItems: 'center',
            gap: 30,
            gridTemplateRows: 'auto 205px',
            alignItems: 'center',
          }}
        >
          <Alert at={33} title="New post from AUSTPIC" body="Software Engineering in the AI Era" />
          {f < open ? (
            <div
              style={{
                color: app.fill,
                fontWeight: 600,
                fontSize: 36,
                display: 'flex',
                alignItems: 'center',
                gap: 12,
                opacity: 1 - tween(f, open - 16, 16),
              }}
            >
              <BellRing
                size={40}
                style={{ transform: `rotate(${18 * Math.sin(f / 3) * (1 - tween(f, 42, 43))}deg)` }}
              />{' '}
              Club notifications
            </div>
          ) : (
            <div style={{ transform: `scale(${pop(f, open)})` }}>
              <Crop screen="alerts" rect={[20, 527, 350, 92]} width={771} r={19} />
            </div>
          )}
        </div>
      </Detail>
    </>
  );
}

export function GradeLock() {
  const { extended, f } = useStage();
  const pin = extended ? 123 : 78;
  const open = extended ? 241 : 161;
  const dots = extended ? [167, 186, 205, 224] : [105, 119, 133, 147];
  const count = dots.filter((at) => f >= at).length;
  return (
    <>
      <AmbientBackdrop side={-1} />
      <Head
        left
        size={84}
        lines={['Lock your CGPA', 'card and results.']}
        sub="Use your 4-digit PIN or your fingerprint."
      />
      <Device
        left
        pages={[
          [0, 'profile'],
          [pin, 'pin'],
          [dots[0], 'pin1'],
          [dots[1], 'pin2'],
          [dots[2], 'pin3'],
          [dots[3], 'pin4'],
          [open, 'results'],
        ]}
      />
      <Detail left at={29} until={pin} y={737} ty={1633}>
        <Crop screen="profile" rect={[20, 193, 350, 122]} width={786} />
      </Detail>
      <Detail left at={pin} until={open + 4}>
        <div
          style={{
            color: app.fill,
            display: 'flex',
            alignItems: 'center',
            gap: 50,
            fontSize: 35,
            fontWeight: 600,
          }}
        >
          <div style={{ textAlign: 'center' }}>
            <div
              style={{
                display: 'flex',
                height: 118,
                justifyContent: 'center',
                alignItems: 'center',
                gap: 16,
              }}
            >
              <LockKeyhole size={53} />
              {dots.map((at, i) => (
                <div
                  key={i}
                  style={{
                    width: 31,
                    height: 31,
                    borderRadius: 35,
                    border: '3px solid ' + app.fill,
                    background: count > i ? app.fill : app.canvas,
                    transform: `scale(${count > i ? 1 + 0.32 * (1 - pop(f, at)) : 1})`,
                  }}
                />
              ))}
            </div>
            4-digit PIN
          </div>
          <span style={{ fontWeight: 400, color: app.muted }}>or</span>
          <div style={{ textAlign: 'center' }}>
            <div style={{ display: 'grid', height: 118, placeItems: 'center', position: 'relative' }}>
              <div
                style={{
                  position: 'absolute',
                  width: 100,
                  height: 100,
                  borderRadius: 100,
                  border: '4px solid ' + app.fill,
                  opacity: 1 - tween(f, pin + 8, 70),
                  transform: `scale(${0.8 + 0.92 * tween(f, pin + 8, 70)})`,
                }}
              />
              <Fingerprint size={85} />
            </div>
            Fingerprint
          </div>
        </div>
      </Detail>
      <Detail left at={open + 12}>
        <Crop screen="results" rect={[20, 74, 350, 132]} width={755} />
      </Detail>
    </>
  );
}
