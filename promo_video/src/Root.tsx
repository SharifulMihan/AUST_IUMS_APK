import { Composition } from 'remotion';
import { AustIumsPromo, duration } from './AustIumsPromo';
import { fps } from './motion';
export const Root = () => (
  <>
    {[true, false].flatMap((extended) =>
      ['16x9', '9x16'].map((aspect) => {
        const id = 'AustIumsPromo-' + aspect + (extended ? '-90s' : '');
        return (
          <Composition
            key={id}
            id={id}
            component={AustIumsPromo}
            fps={fps}
            durationInFrames={duration(extended)}
            width={aspect === '16x9' ? 1920 : 1080}
            height={aspect === '16x9' ? 1080 : 1920}
          />
        );
      }),
    )}
  </>
);
