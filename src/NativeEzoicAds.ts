import type { TurboModule } from 'react-native';
import { TurboModuleRegistry } from 'react-native';

export interface EzoicConfig {
  domain: string;
  autoReadConsent?: boolean;
  subjectToCOPPA?: boolean;
  requestATTBeforeAds?: boolean;
  debugEnabled?: boolean;
  testMode?: boolean;
  /** Record a pageview automatically on native screen changes. Default `true`. */
  autoTrackPageviews?: boolean;
  /**
   * Enable the built-in CMP: the TCF dialog in GDPR regions and the notice and
   * "Do Not Sell" choice in covered US states. Default `true`; set `false` if
   * you run your own CMP.
   */
  cmpEnabled?: boolean;
  /** Present the consent dialog (if required) right after `initialize` succeeds. Default `true`. */
  autoPresentConsent?: boolean;
  /** Whether the app is paid, sent to bidders as OpenRTB `app.paid`. Unset sends nothing. */
  appPaid?: boolean;
}

/**
 * Result of `showRewardedAd`. `earned` is true when the user completed the ad
 * and earned the reward; `type`/`amount` describe the granted reward (empty/0
 * when the ad was dismissed without earning). The public `EzoicRewardedAd.show`
 * maps this to `EzoicReward | null`.
 */
export interface EzoicRewardResult {
  earned: boolean;
  type: string;
  amount: number;
}

/**
 * Wire format of a consent outcome from the native glue (see
 * `parseConsentOutcome`): `type` is one of `notRequired`, `alreadyDecided`,
 * `dismissed`, `alreadyPresenting`, `decided` (with `decision`) or `failed`
 * (with `code` and `message`).
 */
export interface EzoicConsentOutcomeRaw {
  type: string;
  decision?: string;
  code?: number;
  message?: string;
}

export interface Spec extends TurboModule {
  initialize(config: EzoicConfig): Promise<void>;
  setGDPRConsent(applies: boolean, consentString?: string): void;
  setGPPConsent(gppString?: string, sectionIds?: string): void;
  setSubjectToCOPPA(value: boolean): void;
  trackPageview(screen: string | null): Promise<boolean>;
  // Consent: the present* promises always resolve (never reject); a missing
  // host Activity / view controller resolves as failed(-1).
  presentConsentIfRequired(): Promise<EzoicConsentOutcomeRaw>;
  presentConsentSettings(): Promise<EzoicConsentOutcomeRaw>;
  isConsentRequired(): Promise<boolean | null>;
  isPrivacyOptionsRequired(): Promise<boolean | null>;
  resetConsent(): void;
  isBuiltInCmpIncluded(): Promise<boolean>;
  setAppContent(language: string | null, genre: string | null): void;
  setContentUrl(url: string | null): void;
  loadRewardedAd(adUnitIdentifier: string): Promise<void>;
  showRewardedAd(
    adUnitIdentifier: string,
    rewardName: string | null
  ): Promise<EzoicRewardResult>;
  // Discards a loaded, unshown ad so the unit can load again; a no-op while a
  // show is in flight or when nothing is loaded.
  destroyRewardedAd(adUnitIdentifier: string): Promise<void>;
  loadInterstitialAd(adUnitIdentifier: string): Promise<void>;
  showInterstitialAd(adUnitIdentifier: string): Promise<void>;
  destroyInterstitialAd(adUnitIdentifier: string): Promise<void>;
  // Instream video: the native `EzoicInstreamAd` renders nothing — its sole
  // deliverable is a GAM VAST ad-tag URL the host feeds to its own IMA player.
  // The id is numeric here (matches the native controller's `Int`/`Int`
  // adUnitId) and multi-use: a controller is created-or-reused per id and is
  // NOT auto-destroyed. `contentUrl`/`revenueUsd` are nullable unions —
  // codegen maps them to nullable native args (String?/NSString*, Double?/
  // NSNumber*) — because there is no optional-arg precedent for instream on
  // this spec and the native `load`/`reportImpression` accept optionals.
  loadInstreamAd(
    adUnitIdentifier: number,
    contentUrl: string | null
  ): Promise<string>;
  getInstreamNextAdTagUrl(adUnitIdentifier: number): Promise<string | null>;
  reportInstreamImpression(
    adUnitIdentifier: number,
    revenueUsd: number | null
  ): Promise<void>;
  destroyInstreamAd(adUnitIdentifier: number): Promise<void>;
  // Required by NativeEventEmitter for the ad lifecycle events.
  addListener(eventName: string): void;
  removeListeners(count: number): void;
}

export default TurboModuleRegistry.getEnforcing<Spec>('EzoicReactNativeSdk');
