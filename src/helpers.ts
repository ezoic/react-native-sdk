import type { EzoicConfig } from './NativeEzoicAds';

export function normalizeConfig(config: EzoicConfig): EzoicConfig {
  if (!config || !config.domain) {
    throw new Error('EzoicAds.initialize requires a non-empty `domain`.');
  }
  const out: EzoicConfig = { domain: config.domain };
  if (config.autoReadConsent !== undefined)
    out.autoReadConsent = config.autoReadConsent;
  if (config.subjectToCOPPA !== undefined)
    out.subjectToCOPPA = config.subjectToCOPPA;
  if (config.requestATTBeforeAds !== undefined)
    out.requestATTBeforeAds = config.requestATTBeforeAds;
  if (config.debugEnabled !== undefined) out.debugEnabled = config.debugEnabled;
  if (config.testMode !== undefined) out.testMode = config.testMode;
  if (config.autoTrackPageviews !== undefined)
    out.autoTrackPageviews = config.autoTrackPageviews;
  if (config.cmpEnabled !== undefined) out.cmpEnabled = config.cmpEnabled;
  if (config.autoPresentConsent !== undefined)
    out.autoPresentConsent = config.autoPresentConsent;
  if (config.appPaid !== undefined) out.appPaid = config.appPaid;
  return out;
}

export function normalizeSize(size: string | undefined): string {
  if (!size) return '';
  return size
    .split(',')
    .map((s) => s.trim())
    .filter((s) => s.length > 0)
    .join(',');
}

/**
 * The ad unit id as it crosses the bridge: the decimal integer the native SDKs
 * parse it to, as a string (`'012345'` and `12345` both become `'12345'`;
 * surrounding whitespace and a `+` sign are dropped). Anything that isn't a
 * decimal integer is passed through as a string for the native side to reject.
 *
 * iOS keys loaded ads by the parsed `Int` and reports events with
 * `String(Int)`, while Android echoed the string it was given and JS filtered
 * events by that string. Sending the canonical form makes all three agree, so
 * an id written with a leading zero no longer loses its events.
 */
export function coerceAdUnitId(adUnitIdentifier: string | number): string {
  const raw = String(adUnitIdentifier);
  const match = /^\s*([+-]?)([0-9]+)\s*$/.exec(raw);
  if (!match) return raw;
  const digits = match[2]!.replace(/^0+(?=[0-9])/, '');
  return match[1] === '-' && digits !== '0' ? `-${digits}` : digits;
}

/**
 * Height used for a banner before its first `onSizeChange`, when the host
 * style sets none: the tallest requested size, or 50 (the native SDKs' default
 * on a phone: the largest of 728x90, 468x60 and 320x50 that fits) when no
 * `size` is given.
 */
export function initialBannerHeight(size: string | undefined): number {
  let tallest = 0;
  for (const entry of normalizeSize(size).split(',')) {
    const match = /^([0-9]+)x([0-9]+)$/i.exec(entry);
    if (match) tallest = Math.max(tallest, Number(match[2]));
  }
  return tallest > 0 ? tallest : DEFAULT_BANNER_HEIGHT;
}

const DEFAULT_BANNER_HEIGHT = 50;

/**
 * Whether a style (object, array or nested arrays, as `StyleSheet.flatten`
 * reads them) sets `height`. A later entry overrides an earlier one, and an
 * `undefined` or `null` height counts as unset.
 */
export function styleSetsHeight(style: unknown): boolean {
  let sets = false;
  const visit = (s: unknown) => {
    if (Array.isArray(s)) {
      s.forEach(visit);
    } else if (s && typeof s === 'object' && 'height' in s) {
      sets = (s as { height?: unknown }).height != null;
    }
  };
  visit(style);
  return sets;
}

export interface RewardResultLike {
  earned: boolean;
  type: string;
  amount: number;
}

/**
 * Maps the native `showRewardedAd` result to the public reward shape: the
 * `{ type, amount }` reward when earned, otherwise `null` (dismissed unearned).
 */
export function mapRewardResult(
  result: RewardResultLike | null | undefined
): { type: string; amount: number } | null {
  if (result && result.earned) {
    return { type: result.type, amount: result.amount };
  }
  return null;
}
