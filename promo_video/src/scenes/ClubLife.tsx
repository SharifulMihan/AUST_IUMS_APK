import { Img, staticFile } from 'remotion';
import { AmbientBackdrop } from '../components/AmbientBackdrop';
import { Device, Head, Target } from '../components/Story';
import { center, pop, smooth, tween, useStage } from '../motion';
import { app, shadow } from '../theme';
import { Check } from 'lucide-react';

const ids = ['austpic', 'austidc', 'austrc'];
const asset = (id: string, part: string) => staticFile(`assets/clubs/${id}-${part}.png`);
function useClubTiming() {
  const { extended, f } = useStage();
  const [tap, feed, home, second, third] = extended ? [87, 202, 400, 557, 707] : [46, 103, 188, 286, 384];
  return { tap, feed, home, page: tween(f, second, 27, smooth) + tween(f, third, 27, smooth) };
}
// The native PageView measures x=20..370, y=531..709 inside 390 x 844.
// Only the poster track moves, leaving class times and the tab bar fixed.
function Posters({ phone = false }: { phone?: boolean }) {
  const { page } = useClubTiming(),
    active = Math.round(page);
  return (
    <div
      style={
        phone
          ? {
              position: 'absolute',
              left: (20 / 390) * 100 + '%',
              width: (350 / 390) * 100 + '%',
              height: (178 / 844) * 100 + '%',
              top: (531 / 844) * 100 + '%',
              borderRadius: '6.285% / 12.36%',
              overflow: 'hidden',
            }
          : {
              width: '100%',
              aspectRatio: '2',
              position: 'relative',
              borderRadius: 33,
              overflow: 'hidden',
              boxShadow: '0 22px 47px #072e1d31',
            }
      }
    >
      {ids.map((id, i) => (
        <Img
          key={id}
          src={asset(id, 'poster')}
          style={{
            position: 'absolute',
            left: 0,
            top: 0,
            height: '100%',
            width: '100%',
            objectFit: 'cover',
            transform: `translateX(${(i - page) * 100}%)`,
          }}
        />
      ))}
      {phone && (
        <div style={{ position: 'absolute', right: '5%', bottom: '10.6%', display: 'flex', gap: 6 }}>
          {ids.map((id, i) => (
            <div
              key={id}
              style={{
                borderRadius: 10,
                width: i === active ? 18 : 6,
                height: 6,
                background: 'white',
                opacity: i === active ? 1 : 0.58,
              }}
            />
          ))}
        </div>
      )}
    </div>
  );
}
export function ClubLife() {
  const { f, tall } = useStage();
  const { tap, feed, home, page } = useClubTiming(),
    progress = tween(f, home + 7, 44, smooth),
    active = Math.round(page);
  const w = tall ? 852 : 900;
  const x = tall ? 540 : 1334;
  return (
    <>
      <AmbientBackdrop side={-1} />
      <Head
        left
        size={99}
        lines={['Follow your', 'campus clubs.']}
        sub="Choose whose posts appear on Home."
        until={feed + 7}
      />
      <Head
        left
        size={95}
        at={feed + 7}
        until={home + 14}
        lines={['See what’s', 'happening.']}
        sub="Browse events and recruitment posts in Clubs."
      />
      <Head left size={86} at={home + 14} lines={['Club posters', 'right on Home.']} y={62} />
      <Device
        left
        pages={[
          [0, 'beforeFollow'],
          [tap + 5, 'following'],
          [feed, 'feed'],
          [home, 'pic'],
        ]}
      >
        <Target x={330} y={115} at={tap} />
        {f >= home + 24 && <Posters phone />}
      </Device>
      <div
        style={{
          ...center(x, tall ? 1644 : 591, `scale(${0.86 + 0.14 * progress})`),
          width: w,
          opacity: progress,
        }}
      >
        <Posters />
      </div>
      <div
        style={{
          ...center(x, tall ? 1649 + 149 * progress : 730 + 193 * progress),
          display: 'flex',
          alignItems: 'center',
          gap: 20,
          transformOrigin: 'center',
          opacity: 1 - tween(f, home + 7, 20, smooth) + (tall ? 0 : tween(f, home + 31, 20, smooth)),
        }}
      >
        {ids.map((id, i) => {
          const on = i === active;
          const followed = i !== 0 || f >= tap + 13;
          const size = 103 - 44 * progress;
          return (
            <div
              key={id}
              style={{
                position: 'relative',
                display: 'flex',
                width: 267 - 2 * progress,
                padding: `${25 - 10 * progress}px 12px`,
                gap: 15,
                alignItems: 'center',
                justifyContent: 'center',
                flexDirection: progress > 0.52 ? 'row' : 'column',
                borderRadius: 30,
                boxShadow: shadow,
                background: on && progress > 0.7 ? app.yellow : 'white',
                fontWeight: 600,
                fontSize: 33,
                transform: `scale(${pop(f, 24 + 5 * i)})`,
              }}
            >
              <Img
                src={asset(id, 'logo')}
                style={{ width: size, height: size, objectFit: 'contain', borderRadius: 19 }}
              />
              {id.toUpperCase()}
              {progress < 0.45 && (
                <div
                  style={{
                    position: 'absolute',
                    top: 17,
                    right: 24,
                    display: 'grid',
                    placeItems: 'center',
                    background: app.fill,
                    color: 'white',
                    borderRadius: 50,
                    width: 40,
                    height: 40,
                    transform: `scale(${followed ? pop(f, i ? 41 + i * 5 : tap + 13) : 0})`,
                  }}
                >
                  <Check size={28} />
                </div>
              )}
            </div>
          );
        })}
      </div>
      {tall && progress > 0 && (
        <div style={{ ...center(540, 328), display: 'flex', gap: 20, opacity: progress }}>
          {ids.map((id, i) => (
            <div
              key={id}
              style={{
                borderRadius: 24,
                fontSize: 29,
                fontWeight: 600,
                padding: '10px 21px',
                background: i === active ? app.yellow : app.card,
              }}
            >
              {id.toUpperCase()}
            </div>
          ))}
        </div>
      )}
    </>
  );
}
