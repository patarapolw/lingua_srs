// Where the demo is built and screenshots go, and the browsers the checks
// run in: a phone, the foldable unfolded and on its side, a desktop window.

import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');

export const root = path.join(repo, 'build/web');

export const out = path.join(repo, 'build/web_checks');

/// A touch screen with Android Chrome's user agent, [width] × [height].
export const android = (width, height, deviceScaleFactor) => ({
  viewport: { width, height },
  deviceScaleFactor,
  isMobile: true,
  hasTouch: true,
  userAgent:
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 ' +
    '(KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36',
});

/// The browser each kind of check runs in, by the start of its name: a
/// phone, the person's foldable unfolded (under the rail's 800 dp, so with
/// the bottom bar) and on its side (with the rail), a desktop window, and the
/// Windows app's window.
export const profiles = {
  phone: android(360, 740, 3),
  'fold-side': android(832, 750, 2),
  fold: android(750, 832, 2),
  desktop: { viewport: { width: 1440, height: 900 } },
  // The Windows app's window as it first opens (windows/runner/main.cpp),
  // less its 32 px title bar.
  windows: {
    viewport: { width: 1280, height: 688 },
    deviceScaleFactor: 2,
    userAgent:
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ' +
      '(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36',
  },
};

/// The kind of the check [name]: the profile its name starts with.
export const kindOf = (name) =>
  Object.keys(profiles).find((kind) => name.startsWith(`${kind}-`)) ?? 'desktop';
