import { createElement } from 'react';
import { iconData, type IconName } from '@/art/icons.generated';
import { cx } from '@/lib/cx';

export type { IconName };

/**
 * The approved design's outline icon set (1.75 px stroke), rendered as React SVG elements from generated data
 * (scripts/build-art.mjs). Decorative: hidden from assistive technology; the text next to it carries the meaning.
 * Server components only, so the icon table never ships to the browser.
 */
export function Icon({ name, size = 20, className }: { name: IconName; size?: number; className?: string }) {
  return (
    <svg
      className={cx('ic', className)}
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.75}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      {iconData[name].map(([tag, attrs], i) => createElement(tag, { key: i, ...attrs }))}
    </svg>
  );
}
