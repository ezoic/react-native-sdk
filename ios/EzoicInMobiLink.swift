// Links InMobi (Google's InMobi mediation adapter) into the app.
//
// InMobi bids in Ezoic's Google Ad Manager auctions (GAM SDK Bidding) through
// Google's InMobi adapter, which Google Mobile Ads creates at runtime by its
// Objective-C class name (`GADMediationAdapterInMobi`). Nothing references it,
// so without `-ObjC` the static linker would leave the (static) adapter out of
// the app. This reference to the adapter class makes the linker load it; the
// Objective-C class list then keeps it alive under dead stripping. InMobiSDK,
// which the adapter uses, is a dynamic framework that CocoaPods embeds in the
// app.
//
// Unlike Meta, InMobi has no opt-out: EzoicReactNativeSdk.podspec always adds
// the GoogleMobileAdsMediationInMobi pod, so this file is always compiled.
import InMobiAdapter

/// Not API: referenced only to link Google's InMobi adapter. Public, like the
/// dist package's link file, so no optimisation can treat it as unused; it is
/// also read in `EzoicAdsImpl.init`.
public let _ezoicInMobiAdapterClass: AnyClass = GADMediationAdapterInMobi.self
