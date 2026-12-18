// Links InMobi (Google's InMobi mediation adapter) into the app.
//
// InMobi bids in Ezoic's Google Ad Manager auctions (GAM SDK Bidding) through
// Google's InMobi adapter, which Google Mobile Ads creates at runtime by its
// Objective-C class name (`GADMediationAdapterInMobi`). Nothing references it,
// so without `-ObjC` the static linker would leave the (static) adapter out of
// the app. The adapter publishes no header for that class, so this file
// references its class symbol directly, which makes the linker load it; the
// Objective-C class list then keeps it alive under dead stripping. InMobiSDK,
// which the adapter uses, is a dynamic framework that CocoaPods embeds in the
// app.
//
// Unlike Meta, InMobi has no opt-out: EzoicReactNativeSdk.podspec always adds
// the GoogleMobileAdsMediationInMobi pod, so this file is always compiled. The
// module (EzoicReactNativeSdk.mm) calls EzoicInMobiAdapterClass(), which is
// what makes the linker load this file.
#import "EzoicInMobiLink.h"

extern char ezoic_gad_mediation_adapter_inmobi __asm(
    "_OBJC_CLASS_$_GADMediationAdapterInMobi");

// Kept even if a caller's reference is optimised away.
__attribute__((used)) static const void *const ezoicInMobiAdapterClassRef =
    &ezoic_gad_mediation_adapter_inmobi;

const void *EzoicInMobiAdapterClass(void) {
  return &ezoic_gad_mediation_adapter_inmobi;
}
