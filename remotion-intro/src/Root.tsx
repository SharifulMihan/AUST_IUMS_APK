import React from "react";
import { Composition } from "remotion";
import { AmraustIntro } from "./compositions/AmraustIntro";
import { LogoElementsShowcase } from "./compositions/LogoElementsShowcase";

export const RemotionRoot: React.FC = () => {
  return (
    <>
      <Composition
        id="AmraustIntro"
        component={() => <AmraustIntro variant="portrait" />}
        durationInFrames={150}
        fps={60}
        width={1080}
        height={1920}
      />
      <Composition
        id="AmraustIntroLandscape"
        component={() => <AmraustIntro variant="landscape" />}
        durationInFrames={150}
        fps={60}
        width={1920}
        height={1080}
      />
      <Composition
        id="LogoElementsShowcase"
        component={LogoElementsShowcase}
        durationInFrames={150}
        fps={60}
        width={1920}
        height={1080}
      />
    </>
  );
};
