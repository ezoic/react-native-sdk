# @ezoic/react-native-sdk

Ezoic Ads SDK for React Native (Prebid + Google Ad Manager banner, native, interstitial, rewarded, outstream and instream video ads).

A thin React Native (New Architecture) wrapper over the native Ezoic Ads SDKs
for iOS (`EzoicAdsSDK` and its built-in CMP `EzoicCmpSDK`, bundled in this
package) and Android (`com.ezoic.sdk:ezoic-ads-sdk`, via Maven Central). It exposes an imperative
`EzoicAds` TurboModule plus `EzoicBannerView`, `EzoicNativeAdView` and
`EzoicOutstreamAdView` Fabric components, and the `EzoicInstreamAd` controller.

## Requirements

- React Native 0.76+ with the New Architecture enabled.
- iOS 15.0+ and Xcode 26.2+ (required by the native `EzoicAdsSDK` 1.18), Android `minSdk` 24+ and Kotlin 2.2+ (see [Android](#android)).

## Installation

```sh
npm install @ezoic/react-native-sdk@1.35.0
```

### iOS

The native `EzoicAdsSDK` binary framework, the consent core it links
(`EzoicConsentCore`) and the built-in CMP (`EzoicCmpSDK`) are bundled inside
this npm package (`@ezoic/react-native-sdk` 1.35.0 bundles all three at
1.35.0), so CocoaPods does not download an `EzoicAdsSDK` pod and the CocoaPods trunk going read-only
does not affect React Native apps. `pod install` still pulls its dependencies
`PrebidMobile`, `Google-Mobile-Ads-SDK` and `AmazonPublisherServicesSDK` from
CocoaPods as before, plus, from 1.29.0, Google's Meta adapter
`GoogleMobileAdsMediationFacebook` (and `FBAudienceNetwork`) unless you
[leave Meta out](#leaving-meta-out), and, from 1.33.2, Google's InMobi adapter
`GoogleMobileAdsMediationInMobi` (and `InMobiSDK`; see
[InMobi](#inmobi-gam-sdk-bidding)); no `Podfile` changes are needed when
upgrading. From 1.33.2 the pod requires `Google-Mobile-Ads-SDK` 13.3 or later
(`~> 13.3`). If `pod install` reports that it could not find compatible
versions for `Google-Mobile-Ads-SDK` or `AmazonPublisherServicesSDK` (your
`Podfile.lock` still pins an older version), run
`pod update Google-Mobile-Ads-SDK AmazonPublisherServicesSDK` once.

The framework depends on `PrebidMobile` (a Swift source pod). Consuming a
binary Swift framework with Swift dependencies requires framework-based
linkage, so your app's `Podfile` must enable static frameworks:

```ruby
use_frameworks! :linkage => :static
```

Then install pods:

```sh
cd ios && RCT_NEW_ARCH_ENABLED=1 pod install
```

If your app also depends on [`@ezoic/react-native-cmp-sdk`](cmp/README.md)
(not needed: this package already includes the CMP), **keep both packages at
the same version.** This package's pod then takes `EzoicConsentCore` and
`EzoicCmpSDK` from that package's pod instead of its own copies, so the app
links one of each.

Add your Google Ad Manager application ID, `NSUserTrackingUsageDescription`
and the SKAdNetwork IDs to `ios/<YourApp>/Info.plist`; see
[iOS Setup](https://docs.ezoic.com/docs/mobileapps/react-native/#ios-setup).
`SKAdNetworkItems` needs every ID in Ezoic's combined list,
[docs.ezoic.com/skadnetworkids.xml](https://docs.ezoic.com/skadnetworkids.xml),
not just Google's: Apple reads these only from the app's `Info.plist`, and
buyers whose ID is missing (Amazon, InMobi, Meta, Magnite, PubMatic and other
non-Google buyers) can't use SKAdNetwork attribution. That includes InMobi's
`wzmmz9fp6w.skadnetwork` (see [InMobi](#inmobi-gam-sdk-bidding)) and, from
1.29.0, Meta's `v9wttpbfk9.skadnetwork` and `n38lu8286q.skadnetwork` (see
[Meta Audience Network](#meta-audience-network-gam-sdk-bidding)). With
`debugEnabled: true`, `initialize` logs a warning when `Info.plist` has no
`SKAdNetworkItems`, is missing Google's `cstr6suwn9.skadnetwork`, InMobi's
`wzmmz9fp6w.skadnetwork` or either of Meta's IDs, or lists an identifier with
uppercase letters (Apple ignores those).

### Android

The package depends on `com.ezoic.sdk:ezoic-ads-sdk` 1.35.0 from Maven Central,
which brings in the consent core (`com.ezoic.sdk:ezoic-consent-core`), the
Ezoic CMP (`com.ezoic.sdk:ezoic-cmp-sdk`, unless
[removed](#removing-the-built-in-cmp)), Google Mobile Ads (`play-services-ads`) 25.5.0 and Google's
InMobi and Meta mediation adapters ([InMobi](#inmobi-gam-sdk-bidding) and
[Meta](#meta-audience-network-gam-sdk-bidding) bid in Google Ad Manager
auctions; nothing to configure). The wrapper's Kotlin compiles against Google Mobile Ads 25.5.0, so
the app's Kotlin Gradle plugin must be 2.2 or newer. React Native 0.87+
templates already use Kotlin 2.2. On React Native 0.86 and earlier (Kotlin
2.1.20) the build fails with "Module was compiled with an incompatible version
of Kotlin. The binary version of its metadata is 2.3.0, expected version is
2.1.0"; pin the Kotlin Gradle plugin in `android/build.gradle` (setting
`kotlinVersion` alone is not enough, because React Native's Gradle plugin
supplies Kotlin 2.1.20 otherwise):

```groovy
buildscript {
    ext {
        kotlinVersion = "2.2.21"
    }
    dependencies {
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.21")
    }
}
```

## Usage

```tsx
import { EzoicAds, EzoicBannerView } from '@ezoic/react-native-sdk';

// Initialize once, early in app startup. In GDPR regions the built-in consent
// dialog is presented automatically once this resolves (see "Privacy & consent").
await EzoicAds.initialize({ domain: 'example.com' });

// Optional privacy signals. The GPP section depends on the user's US state
// ('8' is California); see "Manual consent".
EzoicAds.setGPPConsent('DBABBg~BVoAAACA.QA', '8');
EzoicAds.setSubjectToCOPPA(false);

// Label the current screen in reporting (see "Pageview labelling").
const tracked = await EzoicAds.trackPageview('Home');

// Render a banner. A hard-coded height is optional: on no-fill the view
// collapses to height 0 (default), and `onSizeChange` reports the creative
// size (or `{ width: 0, height: 0 }` when collapsed).
<EzoicBannerView
  adUnitIdentifier="123456"
  size="300x250"
  style={{ width: 300 }}
  collapseOnNoFill
  onSizeChange={({ width, height }) => console.log('size', width, height)}
  onLoad={() => console.log('loaded')}
  onError={(e) => console.log('error', e.message, e.code)}
  onImpression={() => console.log('impression')}
  onClick={() => console.log('click')}
  onOpen={() => console.log('open')}
  onClose={() => console.log('close')}
/>;
```

`adUnitIdentifier` is a string or number coerced to a native integer (`"012345"`
and `12345` are the same unit). `size` is a `"WxH"` string or comma-separated
list (e.g. `"300x250"`, `"300x250,320x50"`). Without a `height` in `style`, the
banner sizes itself: the tallest requested size (50 when there is no `size`)
until it loads, then the height of the creative it shows. A `height` in `style`
always wins. `collapseOnNoFill` (default `true`) collapses the view to height 0
when a load fails and nothing is displayed. `onSizeChange` receives
`{ width, height }` in dp/pt after a fill, or `{ width: 0, height: 0 }` on
collapse.

The banner loads once the component mounts with all its props applied. Changing
`adUnitIdentifier` or `size` after that destroys the current banner and loads a
new one for the new values; `collapseOnNoFill` applies to the next load outcome
without a reload. Keep the `size` string stable across renders (the component
normalizes whitespace) so re-renders don't trigger reloads.

**Lazy loading** (`lazyLoadEnabled`, default `true`, from 1.35.0): the banner
waits to load until it is visible, at most 200 dp/pt above or below the screen,
and the app is in the foreground. If your app hides the banner until `onLoad`
(`display: 'none'`, `opacity: 0`, or a hidden parent), it never loads: there is
no request and no callback. Show it before it loads, or set
`lazyLoadEnabled={false}`:

```tsx
const [loaded, setLoaded] = useState(false);

<EzoicBannerView
  adUnitIdentifier="123456"
  size="320x50"
  lazyLoadEnabled={false}
  style={{ opacity: loaded ? 1 : 0 }}
  onLoad={() => setLoaded(true)}
/>;
```

**Automatic sizes** (`automaticSizesEnabled`, default `true`, from 1.35.0): with
a single `size`, or none, smaller standard sizes that fit inside it can fill
too, so `size="300x250"` may show a 300x100 or 300x50 ad. A `size` list is used exactly as given. Set it to `false` to keep one
size. In every case only sizes that fit the banner are requested: its width, and
its height if you set one in `style`. If none fits, `onError` reports it, so
don't give the banner a `style` smaller than the ad size you ask for.

Both are read when a load starts; changing them does not reload the banner.

Banners refresh automatically once the current ad is at least 30 seconds old,
or at the interval Ezoic sets for the ad unit, and at least half of the banner
has been on screen continuously for one second. Hidden and background time
counts toward the ad's age, but refresh waits until the app is in the foreground
and the banner is visible, with no load in progress. You do not set a refresh
timer in the app (`refreshIntervalSeconds` and `refreshMaxCount` are deprecated
and ignored). Ezoic's refresh-off setting and refresh count limits still apply.

### Native ads

`EzoicNativeAdView` loads a native ad and renders it in an SDK-built template
`NativeAdView` (headline, icon, media, body and a call-to-action). Unlike the
banner it has no `size` prop — size it with `style` and the template lays its
assets out inside those bounds.

```tsx
import { EzoicAds, EzoicNativeAdView } from '@ezoic/react-native-sdk';

<EzoicNativeAdView
  adUnitIdentifier="123456"
  style={{ width: '100%', height: 300 }}
  onLoad={() => console.log('loaded')}
  onError={(e) => console.log('error', e.message, e.code)}
  onImpression={() => console.log('impression')}
  onClick={() => console.log('click')}
  onOpen={() => console.log('open')}
  onClose={() => console.log('close')}
/>;
```

#### Styling native ads

Pass `adStyle` to restyle the template to match your app. Every key is
optional; leave one out to keep the default (colors left out follow the system
light/dark theme). Colors accept any React Native color string (`'#1E1E2E'`,
`'white'`, `'rgba(0,0,0,0.5)'`); `PlatformColor` values are ignored. Sizes are in
dp/pt. Changing `adStyle` re-renders the ad in place without reloading it.

```tsx
<EzoicNativeAdView
  adUnitIdentifier="123456"
  style={{ width: '100%', height: 360 }}
  adStyle={{
    backgroundColor: '#1E1E2E',
    cornerRadius: 16,
    headlineTextColor: '#FFFFFF',
    bodyTextColor: '#CDD6F4',
    callToActionBackgroundColor: '#89B4FA',
    callToActionTextColor: '#1E1E2E',
    callToActionCornerRadius: 22,
    adLabelText: 'Sponsored',
  }}
/>
```

| Key | Default | Notes |
| --- | --- | --- |
| `backgroundColor` | transparent | Card background |
| `cornerRadius` | `0` | Card corners; content is clipped to them |
| `padding` | `8` | Inner padding |
| `headlineTextColor` / `headlineTextSize` | theme / `16` | Headline is bold |
| `advertiserTextColor` / `advertiserTextSize` | theme / `12` | |
| `bodyTextColor` / `bodyTextSize` | theme / `14` | |
| `callToActionBackgroundColor` / `callToActionTextColor` | platform button | |
| `callToActionTextSize` / `callToActionCornerRadius` | `14` / `4` | Radius applies when a background color is set |
| `mediaHeight` | `175` | Minimum `120`, as Google requires for native media |
| `adLabelText` | `"Ad"` | The ad attribution badge; cannot be blank |
| `adLabelTextColor` / `adLabelBackgroundColor` | `#202124` / `#FBBC04` | |

Give the view enough height for the template; with the defaults about 330
plus any extra padding or larger text.

### Outstream video

`EzoicOutstreamAdView` loads and renders a self-contained outstream video ad.
Like the native ad it has no `size` prop — size it with `style` and the native
view lays the player out inside those bounds. It is view-managed: mounting the
component loads the ad, unmounting destroys it. The player is 16:9, as large as
fits, up to 640x360. From 1.35.0 a view under 300x169 fails with `onError`, so
give it at least that `width` and `height`. Same `collapseOnNoFill`
(default `true`) and `onSizeChange` props as the banner.

```tsx
import { EzoicAds, EzoicOutstreamAdView } from '@ezoic/react-native-sdk';

<EzoicOutstreamAdView
  adUnitIdentifier="123456"
  style={{ width: '100%', height: 250 }}
  collapseOnNoFill
  onSizeChange={({ width, height }) => console.log('size', width, height)}
  onLoad={() => console.log('loaded')}
  onError={(e) => console.log('error', e.message, e.code)}
  onImpression={() => console.log('impression')}
  onClick={() => console.log('click')}
  onOpen={() => console.log('open')}
  onClose={() => console.log('close')}
/>;
```

### Instream video

`EzoicInstreamAd` is a view-less controller for instream (pre/mid/post-roll)
video. **The host owns the video player and the Google IMA SDK** — the SDK
renders nothing; its sole deliverable is a GAM VAST ad-tag URL string you feed
to your own IMA `AdsRequest`. A controller is multi-use and prefetchable: it is
not auto-destroyed, so you `load()` it repeatedly and `destroy()` it yourself.

```tsx
import { EzoicInstreamAd } from '@ezoic/react-native-sdk';

const instream = new EzoicInstreamAd('123456');

// Resolve the VAST ad-tag URL and hand it to your IMA player.
const adTagUrl = await instream.load({ contentUrl: playingVideoUrl });
adsLoader.requestAds({ adTagUrl });

// On an IMA ad error, walk down the floor waterfall to the next tag.
const next = await instream.getNextAdTagUrl(); // null once exhausted
if (next) adsLoader.requestAds({ adTagUrl: next });

// On the IMA STARTED event, fire the Ezoic impression pixel.
await instream.reportImpression({ revenueUsd: 0.012 });

// Release the native controller when done.
await instream.destroy();
```

`load()` rejects on no fill, an uninitialized SDK, or an overlapping load
already in flight for this id; it is safe to call again after a previous load
resolves. `contentUrl` and `revenueUsd` are optional.

## Configuration

`EzoicAds.initialize(config)` accepts:

| Field | Default | |
|---|---|---|
| `domain` | (required) | Your Ezoic domain. |
| `autoReadConsent` | `true` | Read `IABTCF_*` / `IABGPP_*` consent keys written by a CMP. |
| `subjectToCOPPA` | `false` | Treat the user as subject to COPPA. |
| `requestATTBeforeAds` | `true` | iOS only: request App Tracking Transparency before the first ad. |
| `debugEnabled` | `false` | Verbose native logging. |
| `testMode` | `false` | Ezoic $0.00 test ads on debug builds / simulators. Disable before release. |
| `autoTrackPageviews` | `true` | Record a pageview automatically on native screen changes. See [Pageview labelling](#pageview-labelling). |
| `cmpEnabled` | `true` | Enable the built-in CMP (the TCF dialog in GDPR regions, the notice and "Do Not Sell" choice in covered US states). Set `false` if you run your own CMP. |
| `autoPresentConsent` | `true` | Present the consent dialog (if required) right after `initialize` resolves. |
| `appPaid` | unset | Whether your app is a paid app, sent to bidders as OpenRTB `app.paid`. Unset sends nothing. |

### App content

`EzoicAds.setAppContent({ language, genre })` describes your app's content to
bidders (OpenRTB `app.content`) on every later auction, replacing any previous
value. `language` is an ISO-639-1 two-letter code (`'en'`, `'de'`); other values
are dropped with a native warning. `genre` is free text. Call it with no
argument to clear it. It can be called before `initialize`.

```tsx
EzoicAds.setAppContent({ language: 'en', genre: 'News' });
```

### Content URL

Google Ad Manager requests carry a content URL, by default your site
(`https://<domain>/`). `EzoicAds.setContentUrl(url)` (1.33.2) replaces it with
the web page that matches what the current screen shows, so Google can match
ads to the content. It stays until the next call; call it again on each screen
that has its own page. `null` or no argument goes back to your site. The URL
must be an absolute http(s) URL of at most 512 characters; anything else is
dropped with a native warning and your site is sent. It can be called before
`initialize`. An instream `load({ contentUrl })` value still wins for that ad.

```tsx
EzoicAds.setContentUrl('https://example.com/recipes/lasagna');
```

## Meta Audience Network (GAM SDK Bidding)

From 1.29.0 Meta Audience Network bids for your banner, interstitial, rewarded
and native inventory in Ezoic's Google Ad Manager auctions (GAM SDK Bidding),
through Google's Meta mediation adapter. It is on by default. There is nothing
to configure: your app needs no Meta account, placement IDs or code, because
Ezoic maps Meta's placements to your ad units in Google Ad Manager, and Meta
stays dormant until those mappings exist. Meta's impressions report as Google
Ad Manager impressions.

- **What it adds:**
  - **Android:** `com.google.ads.mediation:facebook:6.21.0.3` (Meta Audience
    Network SDK 6.21.0), which `com.ezoic.sdk:ezoic-ads-sdk` (1.29.0 and
    later) brings in transitively. A minified release APK grows by about 2.4 MB. The merged
    manifest gains Meta's `com.facebook.ads.AudienceNetworkActivity`, its
    `AudienceNetworkContentProvider` and a `<queries>` entry for
    `com.facebook.katana`.
  - **iOS:** the pod depends on `GoogleMobileAdsMediationFacebook` 6.21.1.0
    (exactly; it brings `FBAudienceNetwork` 6.21.1 and needs
    `Google-Mobile-Ads-SDK ~> 13.0`, which this package's `~> 13.3`
    satisfies).
    The adapter is static and links into your app: Google Mobile Ads creates
    it by class name only, so the pod references the class
    (`GADMediationAdapterFacebook`) to link it; no `-ObjC` is needed. The
    `FBAudienceNetwork` pod is a dynamic framework, which CocoaPods embeds in
    the app (`Frameworks/FBAudienceNetwork.framework`): its arm64 binary is
    about 7 MB installed, about 2.2 MB compressed. If your app adds Google's
    Meta adapter or `FBAudienceNetwork` itself, use the same versions.
    `FBAudienceNetwork` ships its own privacy manifest; include Meta in your
    App Store privacy answers.
- **SKAdNetwork (iOS):** add Meta's `v9wttpbfk9.skadnetwork` and
  `n38lu8286q.skadnetwork` to `SKAdNetworkItems`. Both are in
  [docs.ezoic.com/skadnetworkids.xml](https://docs.ezoic.com/skadnetworkids.xml);
  with `debugEnabled: true`, `initialize` warns when either is missing.
- **Children under 13:** Meta does not allow its SDK in apps whose primary
  audience is children under 13, or ad requests for users an age gate
  identifies as under 13
  ([Meta's COPPA guidance](https://developers.facebook.com/docs/audience-network/optimization/best-practices/coppa)).
  **Such apps must [leave Meta out](#leaving-meta-out) on both platforms.**
  For other apps, `subjectToCOPPA: true` (or
  `EzoicAds.setSubjectToCOPPA(true)`) also sets Meta's mixed-audience flag,
  and Meta then serves no ads to users in the United States.
- **Consent:** Meta is not on the IAB Global Vendor List. Google's Additional
  Consent provider 89 covers it, which the built-in CMP writes to
  `IABTCF_AddtlConsent` when it is in your domain's AC provider list (with
  your own CMP, make sure it writes that key and lists provider 89). After a
  US privacy opt-out the native SDK turns on Meta's Limited Data Use before
  each Google Ad Manager request, and turns it off when the opt-out is gone.
  On iOS 15 and 16 it also passes the App Tracking Transparency status to
  Meta; don't set it yourself. If your app sets Meta's mixed-audience flag or
  Limited Data Use itself (`AdSettings` / `FBAdSettings`), set them again after
  changing COPPA or consent: Meta keeps one value for each, so the SDK clearing
  its own setting clears yours too.

### Leaving Meta out

Each platform has its own switch; set both. Without Meta the app still builds
and no Meta or Google Meta adapter code is in it.

**iOS:** add this to your **app's** `package.json` (next to its
`dependencies`, like [`includeCmp`](#removing-the-built-in-cmp)), then run
`cd ios && pod install`:

```json
{
  "ezoic": { "includeMeta": false }
}
```

The pod then adds no `GoogleMobileAdsMediationFacebook` dependency and compiles
no reference to the adapter. Absent or `true` includes Meta. The podspec reads
the first `package.json` found walking up from your `Podfile`. The flag has no
effect on Android.

**Android:** exclude the adapter in your app module's Gradle file,
`android/app/build.gradle` (top level, outside the `android { }` and
`dependencies { }` blocks), then rebuild:

```groovy
configurations.configureEach {
    exclude group: "com.google.ads.mediation", module: "facebook"
}
```

Your app has no `com.ezoic.sdk:ezoic-ads-sdk` entry of its own to put an
exclude on (it reaches the app through this package's Gradle module), so the
exclude applies to every configuration. To check, run
`./gradlew :app:dependencies --configuration releaseRuntimeClasspath` in
`android/`: `com.google.ads.mediation:facebook` must not be listed.

## InMobi (GAM SDK Bidding)

InMobi bids for your inventory in Ezoic's Google Ad Manager auctions (GAM SDK
Bidding) through Google's InMobi mediation adapter: on Android since 1.21.0,
on iOS from 1.33.2. There is nothing to configure: your app needs no InMobi
account, placement IDs or code, because Ezoic maps InMobi's placements to your
ad units in Google Ad Manager, and InMobi stays dormant until those mappings
exist. InMobi's impressions report as Google Ad Manager impressions. InMobi is
always included; unlike Meta there is no switch to leave it out.

- **Android:** `com.ezoic.sdk:ezoic-ads-sdk` brings in
  `com.google.ads.mediation:inmobi` transitively.
- **iOS:** the pod depends on `GoogleMobileAdsMediationInMobi` 11.5.0.0
  (exactly; it brings `InMobiSDK` 11.5.0 and needs `Google-Mobile-Ads-SDK`
  13.3 or later, which this package now requires). The adapter is static and
  links into your app: Google Mobile Ads creates it by class name only, so the
  pod references the class (`GADMediationAdapterInMobi`) to link it; no
  `-ObjC` is needed. `InMobiSDK` is a **dynamic framework**, which CocoaPods
  embeds in the app (`Frameworks/InMobiSDK.framework`). If your app links the
  pods only from a framework target and not from the app target, add
  `InMobiSDK` to the app target so it is embedded. If your app adds Google's
  InMobi adapter or `InMobiSDK` itself, use the same versions.
- **SKAdNetwork (iOS):** add InMobi's `wzmmz9fp6w.skadnetwork` to
  `SKAdNetworkItems`. It is in
  [docs.ezoic.com/skadnetworkids.xml](https://docs.ezoic.com/skadnetworkids.xml);
  with `debugEnabled: true`, `initialize` warns when it is missing.
- **Privacy:** nothing to do in your app. Google's adapter passes the
  child-directed setting (`subjectToCOPPA`) to InMobi, and InMobi reads the
  stored TCF and GPP consent strings.

## Privacy & consent

### Built-in CMP (GDPR / TCF 2.4 and US states)

The native SDK includes an IAB TCF 2.4 consent management platform (CMP ID
299). It is on by default (`cmpEnabled: true`) and only does anything for users
in GDPR regions and, from 1.22.2, in the US states with consumer privacy laws;
elsewhere nothing is shown and ads load as before.

**US states (1.22.2).** For users in a covered US state the SDK shows a
non-blocking notice card by itself, once per launch until the user chooses,
with a "Do Not Sell My Information" choice. It writes the IAB GPP keys
(`IABGPP_*`) other SDKs read. US privacy is opt-out, so ads never wait on it,
and `presentConsentIfRequired()` resolves `notRequired` there. There is nothing
to call; the [privacy settings button](#privacy-settings-button-required)
reopens the US settings.

**Not using Ezoic ads?** Ezoic publishers can use the same CMP on its own
through [`@ezoic/react-native-cmp-sdk`](cmp/README.md). Use one package, not
both: this one already includes it.

> **If your app already runs another CMP (UMP, OneTrust, …) you _must_ set
> `cmpEnabled: false`.** See [Using your own CMP](#using-your-own-cmp).
>
> **Upgrading from 1.11.x:** `cmpEnabled` and `autoPresentConsent` default to
> `true`, so GDPR-region users now see the built-in dialog after `initialize`
> and ad loads wait for their decision. If you pass consent yourself, move
> `setGDPRConsent` **before** `initialize` (earlier versions of this README
> showed it after) and set `cmpEnabled: false`; see
> [Manual consent](#manual-consent).

**The dialog is presented for you.** Once `initialize` resolves, the wrapper
calls `presentConsentIfRequired()` once on your behalf (`autoPresentConsent:
true`). Outside GDPR regions, with `cmpEnabled: false`, when another CMP is
present, when you called `setGDPRConsent` before `initialize`, or with
`autoReadConsent: false`, the native SDK returns `notRequired` and nothing is
shown.

In GDPR regions, ad loads wait while the consent dialog is loading or on screen
(at most 5 minutes in total per dialog), and up to 10 seconds while no dialog is
in progress, the dialog is covered, or the app is in the background, then fail
with error code `5001` ([`EzoicErrorCode.consentRequired`](#error-code-5001)).
If native can't show the dialog at all (e.g. network error), it returns
`failed` with the native error code and ads proceed without a TC string
(limited ads). A `failed` outcome with `code: -1` is different: the wrapper had
no foreground screen to present from, native was never called, and ads stay
gated (they wait up to 10 seconds, then fail with `5001`).

To control the timing or read the outcome, turn auto-presentation off and call
`presentConsentIfRequired()` yourself, e.g. from your first screen:

```tsx
import { EzoicAds } from '@ezoic/react-native-sdk';

await EzoicAds.initialize({ domain: 'example.com', autoPresentConsent: false });

const outcome = await EzoicAds.presentConsentIfRequired();
switch (outcome.type) {
  case 'decided':
    console.log('User chose', outcome.decision); // 'acceptAll' | 'rejectAll' | 'custom'
    break;
  case 'failed':
    console.log('Consent UI failed', outcome.code, outcome.message);
    break;
  default:
    break; // 'notRequired' | 'alreadyDecided' | 'dismissed' | 'alreadyPresenting'
}
```

`presentConsentIfRequired()` can be called at any time, and repeat calls are
harmless: you get `alreadyPresenting` while a dialog is in flight and
`alreadyDecided` once a valid decision is stored. Re-present whenever
`isConsentRequired()` is `true` and no decision has been made (e.g. after
`dismissed` or `failed`). Called before initialization finishes, it waits for
the init response. If `initialize` resolves before any screen is showing (no
foreground Activity on Android, no presented view controller on iOS, e.g. a very
early cold start), the automatic presentation is skipped; call
`presentConsentIfRequired()` from your first screen.

The promise always resolves (never rejects) with an `EzoicConsentOutcome`:

| `type` | When |
|---|---|
| `notRequired` | GDPR doesn't apply, the built-in CMP is disabled, another CMP owns consent, or consent is managed by the app (`setGDPRConsent`, or `autoReadConsent: false`) |
| `alreadyDecided` | A still-valid decision is stored; no dialog shown |
| `decided` | The user chose `decision` (`acceptAll`, `rejectAll` or `custom`); the choice is saved |
| `dismissed` | The dialog closed without a choice; ads stay gated for this session |
| `alreadyPresenting` | A consent dialog is already on screen or being prepared |
| `failed` | The dialog couldn't be shown. `code`/`message` come from the native error (`1001` not initialized, `2001` network, `4001` render, `5002` invalid consent). `code: -1` with `message: 'No foreground Activity'` (on both platforms) is wrapper-side: there was no foreground Activity / view controller, native was not called and ads stay gated, so call `presentConsentIfRequired()` again once a screen is showing. Any other `code: -1` means the native error carried no code |

- **`isConsentRequired()`** resolves `true` whenever GDPR applies and the
  built-in CMP is in charge (including after the user has decided), `false`
  otherwise, and `null` until the init request completes or when the server
  sent no consent information.
- **`isPrivacyOptionsRequired()`** (1.22.2) resolves `true` in a GDPR region
  or a covered US state while the built-in CMP handles consent, `false`
  otherwise, and `null` until the init request and the US-state settings have
  loaded. Hide the privacy settings entry point only when it is `false`:
  `null` means not known yet.
- **`resetConsent()`** deletes the stored decision so the dialog shows again
  (ads re-gate until the user decides). The US choice is forgotten too, and
  the US notice shows again at the next launch.
- **`isBuiltInCmpIncluded()`** (1.24.0) resolves `true` when the built-in CMP
  is in the app (the default) and `false` when the app
  [removed it](#removing-the-built-in-cmp). Safe to call before `initialize`.

### Privacy settings button (required)

TCF policy requires users to be able to reopen the dialog and change or
withdraw consent at any time, and US users must be able to change their "Do Not
Sell" choice. Wire `presentConsentSettings()` to a menu item or button that is
reachable unless `isPrivacyOptionsRequired()` is `false` (`null` means not
known yet, so keep the button):

```tsx
const [showPrivacy, setShowPrivacy] = useState(true);
useEffect(() => {
  EzoicAds.isPrivacyOptionsRequired().then((v) => setShowPrivacy(v !== false));
}, []);

{showPrivacy && (
  <Button
    title="Privacy settings"
    onPress={() => EzoicAds.presentConsentSettings()}
  />
)}
```

`presentConsentSettings()` is region-aware (1.22.2):

- In a GDPR region it reopens the TCF dialog with the user's stored choices.
- In a covered US state it opens the US privacy settings and resolves
  `decided` with `acceptAll` (not opted out) or `rejectAll` (opted out), or
  `dismissed` when closed without saving.
- Elsewhere, with `cmpEnabled: false`, or when another CMP is present it
  resolves `notRequired`.

### Using your own CMP

Set `cmpEnabled: false`. The SDK then reads your CMP's `IABTCF_*` (TCF) and
`IABGPP_*` (GPP) keys exactly as before. The built-in CMP also stays out of the
way automatically if it finds `IABTCF_CmpSdkID` set to another CMP's ID.

```tsx
await EzoicAds.initialize({ domain: 'example.com', cmpEnabled: false });
```

#### Removing the built-in CMP

From 1.24.0 you can also leave the built-in CMP's code out of your app. Add
this to your **app's** `package.json` (next to its `dependencies`), together
with `cmpEnabled: false` above:

```json
{
  "ezoic": { "includeCmp": false }
}
```

Then rebuild both platforms (`cd ios && pod install`, and a Gradle build):

- **iOS:** the pod vendors no `EzoicCmpSDK` framework and compiles no reference
  to it.
- **Android:** the package's `ezoic-ads-sdk` dependency excludes
  `com.ezoic.sdk:ezoic-cmp-sdk`. Like the podspec, Gradle reads the first
  `package.json` found walking up from your `android/` project; if it finds
  none, the CMP stays in.

Without the flag (or with `"includeCmp": true`) the CMP is included, as
before. Without the CMP the SDK behaves exactly as with `cmpEnabled: false`:
the `present*` calls resolve as they would then and ads are never gated on
consent; if `cmpEnabled` is still `true`, `initialize` logs a warning that
the CMP is not in the app. `EzoicAds.isBuiltInCmpIncluded()` resolves `false`. The flag has no
effect while the app also depends on `@ezoic/react-native-cmp-sdk`, which
contains the CMP (`pod install` and Gradle print a warning).

```tsx
const included = await EzoicAds.isBuiltInCmpIncluded(); // false
```

### Manual consent

`setGDPRConsent` and the built-in CMP are mutually exclusive. The override
lasts for the current process only, so **call `setGDPRConsent` before
`initialize` on every launch** (or set `cmpEnabled: false`). Otherwise each cold
start begins with the built-in CMP in charge until your call lands: it can gate
ad loads, show its dialog and write `IABTCF_*` keys.

`setGDPRConsent` writes `IABTCF_gdprApplies` and `IABTCF_TCString` for other
SDKs to read, and `setGPPConsent` writes `IABGPP_HDR_GppString` and
`IABGPP_GppSID`. The other `IABTCF_*` / `IABGPP_*` keys (purpose and vendor
consents, per-section keys) are still your CMP's job.

```tsx
EzoicAds.setGDPRConsent(true, '<IAB TCF consent string>');
await EzoicAds.initialize({ domain: 'example.com', cmpEnabled: false });
```

For a US user, pass the GPP string and its section ID. The section depends on
the user's state (`'8'` California, `'9'` Virginia, `'10'` Colorado, …);
`setGPPConsent` with a GPP string from your own CMP also keeps the built-in CMP
from writing GPP keys:

```tsx
EzoicAds.setGPPConsent('DBABBg~BVoAAACA.QA', '8');
```

### Error code 5001

When GDPR applies and the user hasn't decided, ad loads fail after the wait
described above with code `5001`, exported as `EzoicErrorCode.consentRequired`.
Consent is checked when an ad loads, so the code arrives as:

- `code` on the ad views' `onError` (banner, native, outstream);
- `error.userInfo.code` on rejected rewarded, interstitial and instream
  `load()` promises. The rejection's own `code` stays the string `'EzoicAds'`
  and its `message` is the native one ("User consent is required to load
  ads.").

```tsx
import {
  EzoicAds,
  EzoicBannerView,
  EzoicErrorCode,
  EzoicRewardedAd,
} from '@ezoic/react-native-sdk';

<EzoicBannerView
  adUnitIdentifier="123456"
  onError={(e) => {
    if (e.code === EzoicErrorCode.consentRequired) {
      // The user hasn't decided yet; e.g. offer EzoicAds.presentConsentIfRequired().
    }
  }}
/>;

try {
  const ad = await EzoicRewardedAd.load('123456');
  await ad.show();
} catch (e: any) {
  if (e?.userInfo?.code === EzoicErrorCode.consentRequired) {
    await EzoicAds.presentConsentIfRequired();
  }
}
```

## Pageview labelling

Ezoic reports app traffic per *screen*, the way it reports a site per URL. Apps
have no URLs, so the SDK builds one from a label:
`https://<your domain>/<bundle id>/<screen label>`.

The native SDK tracks pageviews automatically, but it only sees native screens:
in a React Native app that is the single host Activity / view controller, so
every JS screen lands in one bucket. Call `trackPageview(screen)` when the user
reaches a screen to give it a name. With React Navigation, do it from the
container's `onStateChange`:

```tsx
import { useRef } from 'react';
import {
  NavigationContainer,
  useNavigationContainerRef,
} from '@react-navigation/native';
import { EzoicAds } from '@ezoic/react-native-sdk';

export default function App() {
  const navigationRef = useNavigationContainerRef();
  const lastRouteName = useRef<string | undefined>(undefined);
  const trackCurrentRoute = () => {
    const name = navigationRef.getCurrentRoute()?.name;
    if (name && name !== lastRouteName.current) {
      lastRouteName.current = name;
      EzoicAds.trackPageview(name);
    }
  };
  return (
    <NavigationContainer
      ref={navigationRef}
      onReady={trackCurrentRoute}
      onStateChange={trackCurrentRoute}
    >
      {/* ... */}
    </NavigationContainer>
  );
}
```

Labels are free text: use `/` for hierarchy (`members/profile`), spaces become
`-`, punctuation is dropped, case is kept. The label is also attached to every
ad request on that screen until the next pageview. A labelled pageview takes
precedence over the automatic one for the same navigation, so there is no
double counting. If you label every screen, set `autoTrackPageviews: false` so
pageviews come only from your calls. `trackPageview()` without a label records
an unlabelled pageview.

## API

- `EzoicAds.initialize(config)` → `Promise<void>` (see [Configuration](#configuration)). Safe to call again, including after a JS reload (Metro, CodePush, Expo) while the native SDK is still initialized: repeat calls share the first call's result, and a failed call is retried by the next one.
- `EzoicAds.setGDPRConsent(applies, consentString?)` → `void` (call before `initialize`)
- `EzoicAds.setGPPConsent(gppString?, sectionIds?)` → `void`
- `EzoicAds.setSubjectToCOPPA(value)` → `void`
- `EzoicAds.trackPageview(screen?)` → `Promise<boolean>`
- `EzoicAds.presentConsentIfRequired()` → `Promise<EzoicConsentOutcome>`
- `EzoicAds.presentConsentSettings()` → `Promise<EzoicConsentOutcome>`
- `EzoicAds.isConsentRequired()` → `Promise<boolean | null>`
- `EzoicAds.isPrivacyOptionsRequired()` → `Promise<boolean | null>` (1.22.2)
- `EzoicAds.resetConsent()` → `void`
- `EzoicAds.isBuiltInCmpIncluded()` → `Promise<boolean>` (1.24.0)
- `EzoicAds.setAppContent({ language?, genre? }?)` → `void` (1.22.2)
- `EzoicAds.setContentUrl(url?)` → `void` (1.33.2, see [Content URL](#content-url))
- `EzoicErrorCode.consentRequired` = `5001`
- `EzoicErrorCode.loadInProgress` = `3007` (native only: the ad views drop it, see [Changes in 1.28.0](#changes-in-1280))
- `<EzoicBannerView adUnitIdentifier size style collapseOnNoFill lazyLoadEnabled automaticSizesEnabled onSizeChange onLoad onError onImpression onClick onOpen onClose />` (`adUnitIdentifier`: `string | number`)
- `<EzoicNativeAdView adUnitIdentifier onLoad onError onImpression onClick onOpen onClose />`
- `<EzoicOutstreamAdView adUnitIdentifier collapseOnNoFill onSizeChange onLoad onError onImpression onClick onOpen onClose />`
- `new EzoicInstreamAd(adUnitIdentifier)`
  - `.load({ contentUrl? })` → `Promise<string>` (GAM VAST ad-tag URL)
  - `.getNextAdTagUrl()` → `Promise<string | null>`
  - `.reportImpression({ revenueUsd? })` → `Promise<void>`
  - `.destroy()` → `Promise<void>`

## Changes in 1.35.0

- Both packages are 1.35.0, use native Android SDK 1.35.0 and bundle the
  iOS 1.35.0 frameworks. There was no 1.34.0 of these packages, so this also
  brings the native 1.34.0 changes.
- **Banners load lazily.** A banner waits until it is visible and close to the
  screen. **If your app shows the banner only after `onLoad`, set the new
  `lazyLoadEnabled={false}`**, or it never loads. See
  [Lazy loading](#usage).
- **Smaller sizes can fill.** With a single `size`, or none, smaller standard
  sizes that fit can fill too. Set the new `automaticSizesEnabled={false}` to
  keep one size. Lists are unchanged.
- Banners request only sizes that fit their measured width, and their height
  when `style` sets one. If none fits, the load fails with `onError`.
- A banner without a `height` in `style` still takes the height of the ad it
  shows. On Android a short ad does not limit the size of the next one.
  **Known issue on iOS:** after a smaller ad fills, refreshes of that banner
  only request sizes up to that ad's height. To avoid it, use a single `size`
  with `automaticSizesEnabled={false}`.
- **Outstream** players are measured from the view, up to 640x360. A view under
  300x169 fails with `onError`.
- **InMobi** can bid through Google Ad Manager in every app where Ezoic has
  mapped its placements: the SDK starts InMobi itself when Google Mobile Ads
  hasn't. It waits for the built-in CMP's consent decision; with your own CMP,
  collect consent before `initialize`. Apps where that isn't active keep InMobi
  bids through Ezoic's own auction.
  - If your app runs InMobi with your own account, let it finish starting before
    `EzoicAds.initialize`. InMobi accepts one account per app.
- **iOS privacy:**
  - Denied or restricted App Tracking Transparency (ATT) no longer sets or
    clears a US opt-out, and the US notice and settings stay available. Existing
    automatic opt-outs stay until the user changes them or you reset consent.
  - Without ATT permission, including before the user is asked, the SDK
    withholds the publisher-provided ID, uses a temporary device ID, requests
    non-personalized ads, limits Meta's data use and skips Amazon. This also
    applies with your own CMP.

## Changes in 1.33.3

- Both packages are 1.33.3, use native Android SDK 1.33.3 and bundle the
  iOS 1.33.3 frameworks.
- Startup requests retry after 1, 2 and 4 seconds when the server cannot be
  reached or returns a server error (5xx). A block or refusal is final. No
  retry starts after 35 seconds; a server that never answers can hold the
  request stage for about 55 seconds.
- On iOS, a Prebid startup failure no longer blocks Google ads. On both
  platforms, startup waits at most 5 seconds for Prebid and uses it once ready.
- If Google Mobile Ads has not started after 35 seconds, `initialize`
  rejects its promise. Your app can call it again to retry.
- This also includes native 1.33.2: banners can refresh once their creative is
  old enough (30 seconds by default) and they have been visible continuously
  for one second. Hidden time counts toward age; refresh still requires the
  banner to be visible and the app in the foreground.
- No public API changes.

## Changes in 1.33.2

- Native SDK 1.33.1 on both platforms, the same as in 1.33.1. Both packages
  are 1.33.2 and bundle the iOS 1.33.1 frameworks.
- **InMobi bids on iOS** in Ezoic's Google Ad Manager auctions (GAM SDK
  Bidding) through Google's InMobi mediation adapter, as it already does on
  Android. This replaces the 1.33.1 note: iOS apps built with CocoaPods now
  get InMobi too. Nothing to configure, and it stays dormant until Ezoic's
  Google Ad Manager has InMobi mappings for your ad units. See
  [InMobi](#inmobi-gam-sdk-bidding).
  - The pod depends on `GoogleMobileAdsMediationInMobi` 11.5.0.0 (`InMobiSDK`
    11.5.0) and links the adapter; `pod install` fetches them. There is no
    opt-out.
  - **Google Mobile Ads iOS 13.3 or later is required** (`~> 13.3`, was
    13.0), because the adapter needs it. If `pod install` can't resolve, run
    `pod update Google-Mobile-Ads-SDK`.
  - `InMobiSDK` is a dynamic framework that CocoaPods embeds in the app. An
    app that links the pods only from a framework target must add `InMobiSDK`
    to its app target.
  - Add InMobi's SKAdNetwork ID `wzmmz9fp6w.skadnetwork` to `Info.plist` if
    it is not there yet.
- **New `EzoicAds.setContentUrl(url)`** sets the page URL sent with Google Ad
  Manager requests for the current screen, in place of your site URL. See
  [Content URL](#content-url).

## Changes in 1.33.1

- Native SDK: Android 1.33.1, iOS 1.33.1. Both packages are 1.33.1 and bundle
  the iOS 1.33.1 frameworks. This is the first release of this package since
  1.29.0, so it brings the native changes of 1.30.0 to 1.33.0 as well.
- A banner whose request gets no ad asks again instead of staying empty: up
  to 3 more times, after 1×, 2× and 4× the refresh interval, and only while
  the banner is on screen.
- Google Ad Manager requests carry a publisher-provided ID (PPID) and a
  content URL (your site, `https://<domain>/`). The PPID is a hash of the
  SDK's per-install id and the domain id; the advertising id is never used.
  It is withheld under COPPA, for a known child, after a US opt-out, for
  non-personalized ads, and whenever the region or the consent data can't be
  read.
- Price-floor steps always end with the zero-floor step, so a request is no
  longer dropped before its last try.
- iOS: native 1.33.0 added InMobi through Google Ad Manager SDK Bidding for
  Swift Package Manager apps. This package installs with CocoaPods, and its
  pod does not include Google's InMobi adapter, so iOS apps built with it
  don't get InMobi through SDK Bidding. Android already includes it.
- No API changes; nothing to change in your app.

## Changes in 1.29.0

- Native SDK: Android 1.29.0, iOS 1.29.0. Both packages are 1.29.0 and bundle
  the iOS 1.29.0 frameworks.
- Meta Audience Network bids in Ezoic's Google Ad Manager auctions (GAM SDK
  Bidding) through Google's Meta mediation adapter. On by default; nothing to
  configure, and it stays dormant until Ezoic's Google Ad Manager has Meta
  mappings for your ad units. See
  [Meta Audience Network](#meta-audience-network-gam-sdk-bidding).
  - Android: `ezoic-ads-sdk` 1.29.0 brings in
    `com.google.ads.mediation:facebook:6.21.0.3`; a minified release APK grows
    by about 2.4 MB.
  - iOS: the pod depends on `GoogleMobileAdsMediationFacebook` 6.21.1.0
    (`FBAudienceNetwork` 6.21.1) and links the adapter; `pod install` fetches
    them. `FBAudienceNetwork` is embedded as a dynamic framework (about 7 MB
    installed, about 2.2 MB compressed).
  - Add Meta's SKAdNetwork IDs `v9wttpbfk9.skadnetwork` and
    `n38lu8286q.skadnetwork` to `Info.plist`.
  - Apps whose primary audience is children under 13 must leave Meta out:
    `"ezoic": { "includeMeta": false }` in the app's `package.json` (iOS) and
    a Gradle exclude of `com.google.ads.mediation:facebook` (Android). See
    [Leaving Meta out](#leaving-meta-out).
- No API changes.

## Changes in 1.28.1

- Native SDK: Android 1.28.1, iOS 1.28.1. Both packages are 1.28.1 and bundle
  the iOS 1.28.1 frameworks.
- The native SDKs identify themselves with their own User-Agent,
  `EzoicAppSDK/<version> (Android|iOS <os>)`, on the requests they send to
  Ezoic (before: `okhttp/4.12.0` on Android, the CFNetwork default on iOS).
- No API changes; nothing to change in your app.

## Changes in 1.28.0

- Native SDK: Android 1.28.0, iOS 1.28.0. Both packages are 1.28.0 and bundle
  the iOS 1.28.0 frameworks.
- Banners without a `height` in `style` are now visible. Before, the Yoga box
  was 0 tall: on Android the banner measured 0 and never showed; on iOS it drew
  over the views below and took no taps. The banner now takes the tallest
  requested `size` (50 without one) until it loads, then the creative's height
  from `onSizeChange`. A `height` you set in `style` still wins, and a collapse
  on no-fill still sets height 0.
- Ad unit ids with a leading zero (`"012345"`) now get their rewarded and
  interstitial events on iOS. Ids are sent to native in canonical form
  (`"12345"`) and both platforms report events with it, so
  `EzoicRewardedAd.adUnitIdentifier` / `EzoicInterstitialAd.adUnitIdentifier`
  hold the canonical form.
- `adUnitIdentifier` accepts a string or a number everywhere:
  `<EzoicBannerView>` (it was `string` only) and `EzoicRewardedAd.load` /
  `EzoicInterstitialAd.load`, like `<EzoicNativeAdView>` and
  `<EzoicOutstreamAdView>`.
- `onFailedToShow`'s `code` is typed `number` (it was `code?: number`); both
  platforms always send it.
- The npm package no longer lists `cpp` and `react-native.config.js` in
  `files`; neither exists. The tarball contents are unchanged.
- New `EzoicErrorCode.loadInProgress` (`3007`). Native SDK 1.28.0 answers a
  second load of an ad view whose previous load is still running with a load
  failure carrying 3007; the first load still reports its own result. The
  banner, native and outstream views drop it: it never reaches `onError`, and
  the view neither collapses nor tears down. Instream is unchanged: an
  overlapping `EzoicInstreamAd.load()` is already rejected ("already loading")
  before it reaches native.
- iOS: the privacy manifests of the native frameworks now reach your app's
  privacy report. From native SDK 1.28.0 each static framework (`EzoicAdsSDK`,
  `EzoicCmpSDK`, `EzoicConsentCore`) ships a `PrivacyInfo.xcprivacy`, but
  CocoaPods copies no files out of a static vendored framework, so both pods
  package each manifest as a resource bundle (`EzoicAdsSDKPrivacyInfo.bundle`,
  `EzoicCmpSDKPrivacyInfo.bundle`, `EzoicConsentCorePrivacyInfo.bundle`), the
  way Google Mobile Ads does. Frameworks without a manifest (iOS 1.27.0 and
  earlier) get no bundle.

## Changes in 1.27.0

- Native SDK: Android 1.26.0, iOS 1.27.0. Both packages are 1.27.0 and bundle
  the iOS 1.27.0 frameworks.
- iOS: if the user denied App Tracking Transparency, the Ezoic CMP now rejects
  consent automatically and shows no dialog; it asks again if the user later
  allows tracking. While tracking is denied (or restricted),
  `presentConsentIfRequired()` and `presentConsentSettings()` (on `EzoicAds`
  and `EzoicCmp`) resolve
  `{ type: 'decided', decision: 'rejectAll' }` without showing anything
  (`presentConsentIfRequired()` gives `{ type: 'alreadyDecided' }` once that
  decision is stored), and `isPrivacyOptionsRequired()` returns `false`.
- No API changes; nothing to change in your app. Android is unchanged.

## Changes in 1.26.0

- Native Android and iOS SDKs are now 1.26.0. The ads and companion CMP
  packages use matching versions and bundle the matching iOS frameworks.
- Banner and outstream bid requests now tell bidders where the ad sits on
  screen (OpenRTB `banner.pos`). The SDK measures the view when it asks for
  bids: in view is above the fold, off screen (further down a scroll view,
  another page) is below the fold, and an anchor reports header or footer. A
  view not yet in a window sends no position. Nothing to change in your app;
  ads placed in view get the stronger signal.

## Changes in 1.25.0

- Native Android and iOS SDKs are now 1.25.0. The ads and companion CMP
  packages use matching versions and bundle the matching iOS frameworks.
- The native SDKs deprecate the rewarded load method with an ad unit identifier.
  This React Native wrapper still requires the number in
  `EzoicRewardedAd.load('123456')`; its API has not changed. The native SDKs
  ignore that number for rewarded ads, so existing calls continue to work.

## Changes in 1.24.0

The first release since 1.22.3; React Native had no 1.23.x.

- Native SDK 1.24.0 on both platforms. Android adds
  `com.ezoic.sdk:ezoic-consent-core`; iOS bundles three frameworks,
  `EzoicConsentCore`, `EzoicAdsSDK` and `EzoicCmpSDK`. No Podfile changes are
  needed.
- The built-in CMP can be removed: `"ezoic": { "includeCmp": false }` in the
  app's `package.json` leaves it out of the iOS and Android builds. Pair it
  with `cmpEnabled: false`; see
  [Removing the built-in CMP](#removing-the-built-in-cmp).
- New `EzoicAds.isBuiltInCmpIncluded()` → `Promise<boolean>`.
- `@ezoic/react-native-cmp-sdk` 1.24.0 bundles `EzoicConsentCore` as well; keep
  it at the same version as this package if you install both.
- No breaking changes; the `failed` consent outcome keeps its `code` /
  `message`. Apps that don't set the flag get the same CMP as before.

## Changes in 1.22.3

- Native SDK: Android 1.22.3, iOS 1.23.2.
- An interstitial that Google renders is closed by the SDK once it has been on
  screen for 20 seconds without being dismissed; `onDismissed` fires and
  `show()` resolves as usual. Only time the ad is in front counts: a store
  page, a browser or the app being in the background pauses it. Rewarded ads
  are never closed this way.
- No API changes; nothing to change in your app.

## Changes in 1.22.2

The first release since 1.21.0; React Native had no 1.22.0 or 1.22.1.

- Native SDK: Android 1.22.2, iOS 1.23.1. iOS bundles two frameworks,
  `EzoicAdsSDK` and the CMP `EzoicCmpSDK`; no Podfile changes are needed.
- Banners loaded without a size get the largest standard size that fits the
  banner's width, not the screen's. Before, a banner narrower than a tablet or
  landscape screen could get a 728x90 it could not show in full.
- Android: a header-bidding banner win keeps its size (300x250 stays 300x250)
  instead of shrinking to about 1x1 inside `EzoicBannerView` and
  `EzoicOutstreamAdView`.
- US-state privacy: the built-in CMP shows a notice and a "Do Not Sell" choice
  in covered US states and writes the IAB GPP keys. Ads never wait on it.
- `presentConsentSettings()` opens the US privacy settings in covered US states.
- New `isPrivacyOptionsRequired()`, `setAppContent({ language, genre })` and the
  `appPaid` configuration field.
- New package [`@ezoic/react-native-cmp-sdk`](cmp/README.md): the same CMP for
  Ezoic publishers whose app doesn't use Ezoic ads. It follows separately; it
  is not on npm yet. Apps using `@ezoic/react-native-sdk` don't need it.
- No breaking changes for React Native apps. (Native apps reading
  `ConsentOutcome.Failed`'s error code need a cast from 1.22.0; this package
  does that and keeps `failed`'s `code` / `message`.)

## License

SEE LICENSE IN LICENSE — Copyright (c) 2026 Ezoic Inc. All rights reserved.
