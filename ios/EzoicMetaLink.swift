// Links Meta Audience Network (Google's Meta mediation adapter) into the app.
//
// Meta bids in Ezoic's Google Ad Manager auctions (GAM SDK Bidding) through
// Google's Meta adapter, which Google Mobile Ads creates at runtime by its
// Objective-C class name (`GADMediationAdapterFacebook`). Nothing references
// it, so without `-ObjC` the static linker would leave the (static) adapter
// out of the app. This reference to the adapter class makes the linker load
// it; the Objective-C class list then keeps it alive under dead stripping.
// FBAudienceNetwork, which the adapter uses, is a dynamic framework that
// CocoaPods embeds in the app.
//
// EZOIC_INCLUDE_META is set by EzoicReactNativeSdk.podspec unless the app's
// package.json has `"ezoic": { "includeMeta": false }`, in which case the pod
// adds no GoogleMobileAdsMediationFacebook dependency and this file compiles
// to nothing.
#if EZOIC_INCLUDE_META
import MetaAdapter

/// Not API: referenced only to link Google's Meta adapter. Public, like the
/// dist package's link file, so no optimisation can treat it as unused; it is
/// also read in `EzoicAdsImpl.init`.
public let _ezoicMetaAdapterClass: AnyClass = GADMediationAdapterFacebook.self
#endif
