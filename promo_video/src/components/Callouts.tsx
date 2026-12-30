import type { CSSProperties, ReactNode } from 'react';
import type { LucideIcon } from 'lucide-react';
import { app, campaign, radius, shadow } from '../theme';
import { pop, reveal, useStage } from '../motion';

export const card: CSSProperties = {
  border: campaign.border,
  background: 'white',
  borderRadius: app.radius.card,
  boxShadow: shadow,
};
export function Pill({
  icon: Icon,
  children,
  at,
  style = {},
  green = false,
}: {
  icon: LucideIcon;
  children: ReactNode;
  at: number;
  style?: CSSProperties;
  green?: boolean;
}) {
  const { f } = useStage();
  const p = pop(f, at, 17);
  return (
    <div
      style={{
        ...card,
        ...reveal(f, at),
        borderRadius: radius.badge,
        width: 'max-content',
        display: 'flex',
        alignItems: 'center',
        gap: 15,
        padding: '17px 27px',
        whiteSpace: 'nowrap',
        fontWeight: 500,
        fontSize: 32,
        transform: `translateY(${24 * (1 - p)}px) scale(${0.92 + 0.08 * p})`,
        background: green ? app.fill : 'white',
        color: green ? 'white' : app.ink,
        borderColor: green ? app.fill : app.line,
        ...style,
      }}
    >
      <Icon size="1.15em" strokeWidth={1.9} color={green ? app.yellow : app.fill} />
      {children}
    </div>
  );
}
