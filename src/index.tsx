import { useState } from 'react';
import { processColor } from 'react-native';
import type { NativeSyntheticEvent, StyleProp, ViewStyle } from 'react-native';
import NativeEzoicAds, { type EzoicConfig } from './NativeEzoicAds';
import EzoicBannerNative from './EzoicBannerViewNativeComponent';
import EzoicNativeAdNative from './EzoicNativeAdViewNativeComponent';
import EzoicOutstreamNative from './EzoicOutstreamAdViewNativeComponent';
import {
  coerceAdUnitId,
  initialBannerHeight,
  normalizeConfig,
  normalizeSize,
  styleSetsHeight,
} from './helpers';
import {
  consentFailure,
  parseConsentOutcome,
  type EzoicConsentOutcome,
} from './EzoicConsent';
import {
  serializeNativeAdStyle,
  type EzoicNativeAdStyle,
} from './EzoicNativeAdStyle';

export type { EzoicConfig };
export type { EzoicNativeAdStyle };
export type { EzoicConsentDecision, EzoicConsentOutcome } from './EzoicConsent';
export {
  EzoicRewardedAd,
  type EzoicReward,
  type EzoicRewardedAdListeners,
} from './EzoicRewardedAd';
export {
  EzoicInterstitialAd,
  type EzoicInterstitialAdListeners,
} from './EzoicInterstitialAd';
export {
  EzoicInstreamAd,
  type EzoicInstreamLoadOptions,
  type EzoicInstreamImpressionOptions,
} from './EzoicInstreamAd';

/**
 * Numeric native error codes: `code` on ad-view `onError` events, and
 * `error.userInfo.code` on rejected rewarded / interstitial / instream
 * `load()` promises (whose own `code` is the string `'EzoicAds'`).
 */
export const EzoicErrorCode = {
  /**
   * GDPR applies and the user hasn't decided: the ad load waited for the
   * consent dialog and timed out. Call `EzoicAds.presentConsentIfRequired()`.
   */
  consentRequired: 5001,
  /**
   * `loadAd()` was called on an ad view while its previous load was still
   * running (native `EzoicError.LoadInProgress` / `.loadInProgress`). The
   * running load continues and reports its own result, so this is not a
   * failure: the banner, outstream and native ad views drop it and never pass
   * it to `onError`, collapse or tear down for it.
   */
  loadInProgress: 3007,
} as const;

/**
 * Wraps an ad view's `onError` so a `loadInProgress` (3007) report, which is
 * not a failure of the running load, never reaches the app. The native
 * view managers drop it too; this keeps the contract if one slips through.
 */
function adViewErrorHandler<E extends { message: string; code: number }>(
  onError: ((error: E) => void) | undefined
) {
  if (!onError) return undefined;
  return (e: NativeSyntheticEvent<E>) => {
    if (e.nativeEvent.code === EzoicErrorCode.loadInProgress) return;
    onError(e.nativeEvent);
  };
}

function presentConsent(
  call: () => Promise<unknown>
): Promise<EzoicConsentOutcome> {
  return call().then(parseConsentOutcome, (e: unknown) =>
    consentFailure(-1, e instanceof Error ? e.message : String(e))
  );
}

/**
 * What the app is about, sent to bidders as OpenRTB `app.content` on every
 * later auction. `language` is an ISO-639-1 two-letter code (`'en'`, `'de'`);
 * other values are dropped (and logged natively). `genre` is free text.
 */
export interface EzoicAppContent {
  language?: string | null;
  genre?: string | null;
}

/** Native `EzoicError.alreadyInitialized`, delivered in `error.userInfo.code`. */
const ALREADY_INITIALIZED = 1002;

let initialization: Promise<void> | null = null;

async function initializeNative(config: EzoicConfig): Promise<void> {
  try {
    await NativeEzoicAds.initialize(config);
  } catch (e) {
    const code = (e as { userInfo?: { code?: unknown } } | null)?.userInfo
      ?.code;
    if (code !== ALREADY_INITIALIZED) throw e;
    // The native SDK outlives JS reloads (Metro, CodePush, Expo), so it is
    // already up; only the consent prompt the native success path runs is owed.
    if (config.autoPresentConsent !== false) {
      NativeEzoicAds.presentConsentIfRequired().catch(() => {});
    }
  }
}

export const EzoicAds = {
  /**
   * Initializes the native SDK. Safe to call more than once: concurrent and
   * later calls share the first call's result (the first `config` wins), a JS
   * reload resolves even though the native SDK is already initialized, and a
   * failed call is retried by the next one.
   */
  initialize(config: EzoicConfig): Promise<void> {
    const normalized = normalizeConfig(config);
    if (initialization) return initialization;
    const pending = initializeNative(normalized);
    initialization = pending;
    pending.catch(() => {
      if (initialization === pending) initialization = null;
    });
    return pending;
  },
  setGDPRConsent(applies: boolean, consentString?: string): void {
    NativeEzoicAds.setGDPRConsent(applies, consentString);
  },
  setGPPConsent(gppString?: string, sectionIds?: string): void {
    NativeEzoicAds.setGPPConsent(gppString, sectionIds);
  },
  setSubjectToCOPPA(value: boolean): void {
    NativeEzoicAds.setSubjectToCOPPA(value);
  },
  /**
   * Records a pageview. Pass a `screen` label (e.g. `'Home'`,
   * `'members/profile'`) to name the screen in Ezoic reporting; without one
   * the pageview lands on a single app-wide bucket.
   */
  trackPageview(screen?: string): Promise<boolean> {
    return NativeEzoicAds.trackPageview(screen ?? null);
  },
  /**
   * Shows the built-in consent dialog if this user must decide (GDPR applies,
   * no valid stored decision). Runs automatically after `initialize` unless
   * `autoPresentConsent: false`; repeat calls are harmless. Always resolves.
   */
  presentConsentIfRequired(): Promise<EzoicConsentOutcome> {
    return presentConsent(() => NativeEzoicAds.presentConsentIfRequired());
  },
  /**
   * The "Privacy settings" entry point. In a GDPR region it re-opens the
   * consent dialog with the user's stored choices; in a covered US state it
   * opens the US privacy settings (`decided` with `acceptAll` = not opted out,
   * `rejectAll` = opted out; `dismissed` = closed without saving). Resolves
   * `notRequired` elsewhere. Show the entry point while
   * `isPrivacyOptionsRequired()` is `true`. Always resolves.
   */
  presentConsentSettings(): Promise<EzoicConsentOutcome> {
    return presentConsent(() => NativeEzoicAds.presentConsentSettings());
  },
  /**
   * `true` when GDPR applies and the built-in CMP handles consent, `false`
   * otherwise, `null` until the init request completes or when the server
   * sent no consent information.
   */
  isConsentRequired(): Promise<boolean | null> {
    return NativeEzoicAds.isConsentRequired().then((v) => v ?? null);
  },
  /**
   * `true` in a GDPR region or a covered US state while the built-in CMP
   * handles consent: show a "Privacy choices" entry point that calls
   * `presentConsentSettings()`. `false` otherwise, `null` until the init
   * request and the US-state settings have loaded.
   */
  isPrivacyOptionsRequired(): Promise<boolean | null> {
    return NativeEzoicAds.isPrivacyOptionsRequired().then((v) => v ?? null);
  },
  /**
   * Deletes the decision stored by the built-in CMP so the dialog shows again.
   * The US-state choice is forgotten too; the US notice shows at next launch.
   */
  resetConsent(): void {
    NativeEzoicAds.resetConsent();
  },
  /**
   * Whether the built-in CMP is in this app: `true` unless the app's
   * `package.json` sets `"ezoic": { "includeCmp": false }` (see README
   * "Using your own CMP"). Without it the SDK behaves as with
   * `cmpEnabled: false`. Safe to call before `initialize`.
   */
  isBuiltInCmpIncluded(): Promise<boolean> {
    return NativeEzoicAds.isBuiltInCmpIncluded();
  },
  /**
   * Describes the app's content to bidders, replacing any previous value.
   * Call with no argument (or both fields unset) to clear it. Safe to call
   * before `initialize`.
   */
  setAppContent(content?: EzoicAppContent): void {
    NativeEzoicAds.setAppContent(
      content?.language ?? null,
      content?.genre ?? null
    );
  },
  /**
   * Sets the content URL sent on Google Ad Manager requests: the web page that
   * matches what the current screen shows, so Google can match ads to the
   * content. It stays until the next call; call it again on each screen that
   * has its own page. `null`, an empty string or no argument goes back to the
   * default, your site (`https://<domain>/`). The URL must be an absolute
   * http(s) URL of at most 512 characters; anything else is dropped with a
   * native warning. Safe to call before `initialize`.
   */
  setContentUrl(url?: string | null): void {
    NativeEzoicAds.setContentUrl(url ?? null);
  },
};

export interface EzoicBannerError {
  message: string;
  code: number;
}

/**
 * Displayed ad size in dp (Android) / points (iOS). `{ width: 0, height: 0 }`
 * means the native view collapsed after a terminal no-fill.
 */
export interface EzoicAdSize {
  width: number;
  height: number;
}

interface AdViewSizeState {
  /** The ad view the state belongs to (ad unit, size); a change resets it. */
  key: string;
  collapsed: boolean;
  /** Last non-zero height from `onSizeChange`, or null before one. */
  height: number | null;
}

/**
 * Tracks an ad view's size from the native `onSizeChange` event and returns
 * the style to render with plus the handler to attach to the native component.
 *
 * - Collapsed (a `{ height: 0 }` event) with `collapseOnNoFill` on: the host
 *   style is overridden with `height: 0` so the Yoga box shrinks along with
 *   the native view; a non-zero size restores it.
 * - Otherwise, when `autoHeight` is given and the host style sets no height,
 *   the view gets the reported creative height, `autoHeight` until the first
 *   event. Without it the Yoga box would be 0 tall: the native ad is added
 *   from native code, so Yoga can't measure it.
 *
 * A new `key` (the native view replaced its ad) starts over. The user's
 * `onSizeChange` always receives the plain `{ width, height }` payload.
 */
function useAdViewSizeStyle(
  key: string,
  style: StyleProp<ViewStyle>,
  collapseOnNoFill: boolean,
  onSizeChange?: (size: EzoicAdSize) => void,
  autoHeight?: number
) {
  const [stored, setState] = useState<AdViewSizeState>({
    key,
    collapsed: false,
    height: null,
  });
  let state = stored;
  if (state.key !== key) {
    state = { key, collapsed: false, height: null };
    setState(state);
  }
  const handleSizeChange = (e: NativeSyntheticEvent<EzoicAdSize>) => {
    const { width, height } = e.nativeEvent;
    setState((prev) => {
      const base = prev.key === key ? prev : { key, height: null };
      return {
        key,
        collapsed: height === 0,
        height: height > 0 ? height : base.height,
      };
    });
    onSizeChange?.({ width, height });
  };
  let resolvedStyle: StyleProp<ViewStyle> = style;
  if (collapseOnNoFill !== false && state.collapsed) {
    resolvedStyle = [style, { height: 0 }];
  } else if (autoHeight !== undefined && !styleSetsHeight(style)) {
    resolvedStyle = [style, { height: state.height ?? autoHeight }];
  }
  return { style: resolvedStyle, onSizeChange: handleSizeChange };
}

export interface EzoicBannerViewProps {
  /** The Ezoic ad unit id; a string or number, coerced to a native integer. */
  adUnitIdentifier: string | number;
  /** `"WxH"` or a comma-separated list. Omitted: the native SDK picks the size. */
  size?: string;
  /**
   * Without a `height` here the banner sizes itself: the tallest requested
   * `size` (50 with none) until it loads, then the creative's height.
   */
  style?: StyleProp<ViewStyle>;
  /** Collapse the view (height 0) when a load fails and no ad is displayed. Default `true`. */
  collapseOnNoFill?: boolean;
  /**
   * Wait to load until the banner is visible and at most 200 dp/pt above or
   * below the screen. Default `true`. A hidden banner (`display: 'none'`,
   * `opacity: 0`) never loads, so set `false` if you show it only after `onLoad`.
   */
  lazyLoadEnabled?: boolean;
  /**
   * Let smaller standard sizes that fit compete when `size` is a single size or
   * omitted. Default `true`; a list is used as given. Read when a load starts.
   */
  automaticSizesEnabled?: boolean;
  /** @deprecated Ignored: Ezoic sets the banner refresh interval. */
  refreshIntervalSeconds?: number | null;
  /** @deprecated Ignored: Ezoic sets the banner refresh limit. */
  refreshMaxCount?: number | null;
  onLoad?: () => void;
  onError?: (error: EzoicBannerError) => void;
  onImpression?: () => void;
  onClick?: () => void;
  onOpen?: () => void;
  onClose?: () => void;
  /** Displayed ad size changed: the creative size after a load, or 0x0 on collapse. */
  onSizeChange?: (size: EzoicAdSize) => void;
}

export function EzoicBannerView(props: EzoicBannerViewProps) {
  const {
    adUnitIdentifier,
    size,
    style,
    collapseOnNoFill = true,
    lazyLoadEnabled = true,
    automaticSizesEnabled = true,
    onLoad,
    onError,
    onImpression,
    onClick,
    onOpen,
    onClose,
    onSizeChange,
    ...rest
  } = props;
  const id = coerceAdUnitId(adUnitIdentifier);
  const normalizedSize = normalizeSize(size);
  const collapsible = useAdViewSizeStyle(
    `${id}|${normalizedSize}`,
    style,
    collapseOnNoFill,
    onSizeChange,
    initialBannerHeight(normalizedSize)
  );
  return (
    <EzoicBannerNative
      {...rest}
      style={collapsible.style}
      adUnitIdentifier={id}
      size={normalizedSize}
      collapseOnNoFill={collapseOnNoFill}
      lazyLoadEnabled={lazyLoadEnabled}
      automaticSizesEnabled={automaticSizesEnabled}
      autoHeight={!styleSetsHeight(style)}
      // Deprecated and ignored: Ezoic sets banner refresh.
      refreshIntervalSeconds={undefined}
      refreshMaxCount={undefined}
      onLoad={onLoad ? () => onLoad() : undefined}
      onError={adViewErrorHandler(onError)}
      onImpression={onImpression ? () => onImpression() : undefined}
      onAdClick={onClick ? () => onClick() : undefined}
      onOpen={onOpen ? () => onOpen() : undefined}
      onClose={onClose ? () => onClose() : undefined}
      onSizeChange={collapsible.onSizeChange}
    />
  );
}

export interface EzoicNativeAdError {
  message: string;
  code: number;
}

export interface EzoicNativeAdViewProps {
  adUnitIdentifier: string | number;
  style?: StyleProp<ViewStyle>;
  /** Colors, text sizes, corner radius and more for the ad template. */
  adStyle?: EzoicNativeAdStyle;
  onLoad?: () => void;
  onError?: (error: EzoicNativeAdError) => void;
  onImpression?: () => void;
  onClick?: () => void;
  onOpen?: () => void;
  onClose?: () => void;
}

/**
 * Renders a native ad in the native SDK's template (an "Ad" label, icon,
 * headline, advertiser, media, body and call-to-action button). The component
 * fills the bounds it is given by its RN style, so size it with `style` (e.g.
 * `{ width: '100%', height: 300 }`); style the template itself with `adStyle`.
 */
export function EzoicNativeAdView(props: EzoicNativeAdViewProps) {
  const {
    adUnitIdentifier,
    adStyle,
    onLoad,
    onError,
    onImpression,
    onClick,
    onOpen,
    onClose,
    ...rest
  } = props;
  return (
    <EzoicNativeAdNative
      {...rest}
      adUnitIdentifier={coerceAdUnitId(adUnitIdentifier)}
      adStyleJson={serializeNativeAdStyle(adStyle, processColor)}
      onLoad={onLoad ? () => onLoad() : undefined}
      onError={adViewErrorHandler(onError)}
      onImpression={onImpression ? () => onImpression() : undefined}
      onAdClick={onClick ? () => onClick() : undefined}
      onOpen={onOpen ? () => onOpen() : undefined}
      onClose={onClose ? () => onClose() : undefined}
    />
  );
}

export interface EzoicOutstreamAdError {
  message: string;
  code: number;
}

export interface EzoicOutstreamAdViewProps {
  adUnitIdentifier: string | number;
  style?: StyleProp<ViewStyle>;
  /** Collapse the view (height 0) when a load fails and no ad is displayed. Default `true`. */
  collapseOnNoFill?: boolean;
  onLoad?: () => void;
  onError?: (error: EzoicOutstreamAdError) => void;
  onImpression?: () => void;
  onClick?: () => void;
  onOpen?: () => void;
  onClose?: () => void;
  /** Displayed ad size changed: the creative size after a load, or 0x0 on collapse. */
  onSizeChange?: (size: EzoicAdSize) => void;
}

/**
 * Renders an outstream video ad in an SDK-built player. Outstream video runs on
 * its own (not inside host video content), so the SDK owns the player and this
 * component only needs a size. Fills the bounds it is given by its RN style, so
 * size it with `style` (e.g. `{ width: '100%', height: 200 }`); under 300x169 the
 * load fails. While collapsed
 * after a no-fill (see `collapseOnNoFill`) the height is forced to 0.
 */
export function EzoicOutstreamAdView(props: EzoicOutstreamAdViewProps) {
  const {
    adUnitIdentifier,
    style,
    collapseOnNoFill = true,
    onLoad,
    onError,
    onImpression,
    onClick,
    onOpen,
    onClose,
    onSizeChange,
    ...rest
  } = props;
  const id = coerceAdUnitId(adUnitIdentifier);
  const collapsible = useAdViewSizeStyle(
    id,
    style,
    collapseOnNoFill,
    onSizeChange
  );
  return (
    <EzoicOutstreamNative
      {...rest}
      style={collapsible.style}
      adUnitIdentifier={id}
      collapseOnNoFill={collapseOnNoFill}
      onLoad={onLoad ? () => onLoad() : undefined}
      onError={adViewErrorHandler(onError)}
      onImpression={onImpression ? () => onImpression() : undefined}
      onAdClick={onClick ? () => onClick() : undefined}
      onOpen={onOpen ? () => onOpen() : undefined}
      onClose={onClose ? () => onClose() : undefined}
      onSizeChange={collapsible.onSizeChange}
    />
  );
}
