import Foundation
import UIKit
import EzoicAdsSDKBinary

/// Native `EzoicError.loadInProgress` (1.28.0): `loadAd()` was called while the
/// view's previous load was still running. The running load continues and
/// reports its own result, so the ad view hosts treat it as no event at all (no
/// onError to JS, no collapse, no teardown). Compared by code so the module
/// also builds against SDKs that predate the case.
let ezoicLoadInProgressCode = 3007

@objc public class EzoicAdsImpl: NSObject {

  /// Set by the Obj-C module to forward rewarded lifecycle events to JS.
  @objc public var eventEmitter: ((String, [String: Any]) -> Void)?

  /// Set by the Obj-C module to resolve the view controller consent dialogs
  /// are presented from (`RCTPresentedViewController()`). Called on main.
  @objc public var hostViewControllerProvider: (() -> UIViewController?)?

  override public init() {
    #if EZOIC_INCLUDE_CMP
    // A static link only loads object files something references. This class
    // is always linked (the module creates it), so referencing the provider
    // global here makes the linker load ios/EzoicCmpLink.swift and the CMP.
    _ = _ezoicBuiltInCmpProviderClass
    #endif
    #if EZOIC_INCLUDE_META
    // Same for ios/EzoicMetaLink.swift and Google's Meta adapter, which Google
    // Mobile Ads creates by class name only.
    _ = _ezoicMetaAdapterClass
    #endif
    // And for ios/EzoicInMobiLink.swift and Google's InMobi adapter (always
    // included).
    _ = _ezoicInMobiAdapterClass
    super.init()
  }

  /// Loaded rewarded ads awaiting `show`, keyed by ad unit id.
  private var rewardedAds: [Int: EzoicRewardedAd] = [:]

  /// In-flight `show` calls, keyed by ad unit id.
  private var pendingShows: [Int: PendingRewardShow] = [:]

  private final class PendingRewardShow {
    let resolve: (Any?) -> Void
    let reject: (String, String, NSError?) -> Void
    var reward: EzoicReward?
    init(resolve: @escaping (Any?) -> Void, reject: @escaping (String, String, NSError?) -> Void) {
      self.resolve = resolve
      self.reject = reject
    }
  }

  /// Loaded interstitial ads awaiting `show`, keyed by ad unit id.
  private var interstitialAds: [Int: EzoicInterstitialAd] = [:]

  /// In-flight interstitial `show` calls, keyed by ad unit id.
  private var pendingInterstitialShows: [Int: PendingInterstitialShow] = [:]

  private final class PendingInterstitialShow {
    let resolve: (Any?) -> Void
    let reject: (String, String, NSError?) -> Void
    init(resolve: @escaping (Any?) -> Void, reject: @escaping (String, String, NSError?) -> Void) {
      self.resolve = resolve
      self.reject = reject
    }
  }

  /// Ad unit ids with an in-flight rewarded `load`.
  private var loadingRewarded: Set<Int> = []

  /// Ad unit ids with an in-flight interstitial `load`.
  private var loadingInterstitial: Set<Int> = []

  /// Active instream controllers, keyed by ad unit id. Instream is multi-use and
  /// NOT auto-destroying, so this impl retains each controller across load
  /// cycles (and is its `weak` delegate) until `destroyInstreamAd`.
  private var instreamAds: [Int: EzoicInstreamAd] = [:]

  /// In-flight instream `load` calls, keyed by ad unit id. Doubles as the
  /// duplicate-load guard: the native `load` is a silent no-op while already
  /// loading, so an unguarded second promise would hang forever.
  private var pendingInstreamLoads: [Int: PendingInstreamLoad] = [:]

  private final class PendingInstreamLoad {
    let resolve: (Any?) -> Void
    let reject: (String, String, NSError?) -> Void
    /// Set once the promise is fulfilled so a late delegate callback (or a
    /// destroy that already settled it) cannot double-settle it.
    var settled: Bool = false
    init(resolve: @escaping (Any?) -> Void, reject: @escaping (String, String, NSError?) -> Void) {
      self.resolve = resolve
      self.reject = reject
    }
  }

  /// Runs `work` on the main thread. The ad/pending/loading dictionaries and
  /// every native load/show call touch UIKit and this shared state, so they must
  /// only run on main. Delegate callbacks already arrive on main.
  private func onMain(_ work: @escaping () -> Void) {
    if Thread.isMainThread {
      work()
    } else {
      DispatchQueue.main.async(execute: work)
    }
  }

  @objc public func initialize(_ config: NSDictionary,
                               resolve: @escaping (Any?) -> Void,
                               reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let domain = config["domain"] as? String, !domain.isEmpty else {
        reject("EzoicAds", "initialize requires a non-empty `domain`.", nil)
        return
      }
      let configuration = EzoicConfiguration(
        domain: domain,
        autoReadConsent: (config["autoReadConsent"] as? Bool) ?? true,
        subjectToCOPPA: (config["subjectToCOPPA"] as? Bool) ?? false,
        requestATTBeforeAds: (config["requestATTBeforeAds"] as? Bool) ?? true,
        debugEnabled: (config["debugEnabled"] as? Bool) ?? false,
        testMode: (config["testMode"] as? Bool) ?? false,
        autoTrackPageviews: (config["autoTrackPageviews"] as? Bool) ?? true,
        cmpEnabled: (config["cmpEnabled"] as? Bool) ?? true,
        appPaid: config["appPaid"] as? Bool
      )
      let autoPresentConsent = (config["autoPresentConsent"] as? Bool) ?? true
      EzoicAds.shared.initialize(with: configuration) { result in
        switch result {
        case .success:
          resolve(nil)
          if autoPresentConsent {
            self?.presentConsentAfterInit(debug: configuration.debugEnabled)
          }
        case .failure(let error):
          reject("EzoicAds", error.localizedDescription, Self.loadError(error))
        }
      }
    }
  }

  /// Whether the built-in CMP is linked into the app (`false` when the app's
  /// package.json sets `"ezoic": { "includeCmp": false }`).
  @objc public static func isBuiltInCmpIncluded() -> Bool {
    return EzoicAds.isBuiltInCmpIncluded
  }

  @objc public func setGDPRConsent(_ applies: Bool, consentString: String?) {
    onMain {
      EzoicAds.shared.setGDPRConsent(applies: applies, consentString: consentString)
    }
  }

  @objc public func setGPPConsent(_ gppString: String?, sectionIds: String?) {
    onMain {
      EzoicAds.shared.setGPPConsent(gppString: gppString, sectionIds: sectionIds)
    }
  }

  @objc public func setSubjectToCOPPA(_ value: Bool) {
    onMain {
      EzoicAds.shared.setSubjectToCOPPA(value)
    }
  }

  @objc public func trackPageview(_ screen: String?, resolve: @escaping (Any?) -> Void) {
    onMain {
      let completion: (Bool) -> Void = { success in resolve(NSNumber(value: success)) }
      if let screen = screen, !screen.isEmpty {
        EzoicAds.shared.trackPageview(screen: screen, completion: completion)
      } else {
        EzoicAds.shared.trackPageview(completion: completion)
      }
    }
  }

  /// `error` as an `NSError` whose `userInfo` also carries the numeric
  /// `EzoicError.code`, which JS reads as `error.userInfo.code` on a rejection.
  private static func loadError(_ error: EzoicError) -> NSError {
    let bridged = error as NSError
    var userInfo = bridged.userInfo
    userInfo[NSLocalizedDescriptionKey] = error.localizedDescription
    userInfo["code"] = error.code
    return NSError(domain: bridged.domain, code: bridged.code, userInfo: userInfo)
  }

  // MARK: - Consent

  /// Presents the consent dialog once after a successful `initialize`. Native
  /// returns `.notRequired` outside GDPR / with `cmpEnabled: false` / with
  /// another CMP or manual consent, so this is a no-op there. The outcome is
  /// only logged; publishers wanting it call `presentConsentIfRequired`.
  private func presentConsentAfterInit(debug: Bool) {
    onMain { [weak self] in
      guard let host = self?.hostViewControllerProvider?() else {
        if debug { NSLog("[EzoicReactNativeSdk] autoPresentConsent skipped: no foreground view controller") }
        return
      }
      EzoicAds.shared.presentConsentIfRequired(from: host) { outcome in
        if debug { NSLog("[EzoicReactNativeSdk] autoPresentConsent outcome: %@", String(describing: outcome)) }
      }
    }
  }

  @objc public func presentConsentIfRequired(_ resolve: @escaping (Any?) -> Void) {
    presentConsent(resolve) { host, completion in
      EzoicAds.shared.presentConsentIfRequired(from: host, completion: completion)
    }
  }

  @objc public func presentConsentSettings(_ resolve: @escaping (Any?) -> Void) {
    presentConsent(resolve) { host, completion in
      EzoicAds.shared.presentConsentSettings(from: host, completion: completion)
    }
  }

  @objc public func isConsentRequired(_ resolve: @escaping (Any?) -> Void) {
    onMain {
      resolve(EzoicAds.shared.isConsentRequired.map { NSNumber(value: $0) })
    }
  }

  @objc public func isPrivacyOptionsRequired(_ resolve: @escaping (Any?) -> Void) {
    onMain {
      resolve(EzoicAds.shared.isPrivacyOptionsRequired.map { NSNumber(value: $0) })
    }
  }

  @objc public func resetConsent() {
    onMain {
      EzoicAds.shared.resetConsent()
    }
  }

  @objc public func setAppContent(_ language: String?, genre: String?) {
    onMain {
      EzoicAds.shared.setAppContent(language: language, genre: genre)
    }
  }

  @objc public func setContentUrl(_ url: String?) {
    EzoicAds.shared.setContentUrl(url)
  }

  /// Presents from the top-most view controller on main and always resolves
  /// with an outcome dictionary; with no view controller it resolves `failed(-1)`.
  private func presentConsent(
    _ resolve: @escaping (Any?) -> Void,
    _ present: @escaping (UIViewController, @escaping (ConsentOutcome) -> Void) -> Void
  ) {
    onMain { [weak self] in
      guard let host = self?.hostViewControllerProvider?() else {
        resolve(Self.consentFailure(code: Self.noHostCode, message: Self.noHostMessage))
        return
      }
      present(host) { outcome in resolve(Self.consentOutcomeMap(outcome)) }
    }
  }

  private static let noHostCode = -1
  private static let noHostMessage = "No foreground Activity"
  private static let unknownErrorCode = -1

  private static func consentFailure(code: Int, message: String) -> [String: Any] {
    return ["type": "failed", "code": code, "message": message]
  }

  private static func consentOutcomeMap(_ outcome: ConsentOutcome) -> [String: Any] {
    switch outcome {
    case .notRequired:
      return ["type": "notRequired"]
    case .alreadyDecided:
      return ["type": "alreadyDecided"]
    case .dismissed:
      return ["type": "dismissed"]
    case .alreadyPresenting:
      return ["type": "alreadyPresenting"]
    case .decided(let decision):
      let name: String
      switch decision {
      case .acceptAll: name = "acceptAll"
      case .rejectAll: name = "rejectAll"
      case .custom: name = "custom"
      @unknown default: return consentFailure(code: -1, message: "Unrecognized outcome")
      }
      return ["type": "decided", "decision": name]
    case .failed(let error):
      // `EzoicError` through `EzoicAds`, `CmpError` from the CMP; both carry the same codes.
      return consentFailure(code: (error as? EzoicErrorCode)?.code ?? unknownErrorCode, message: error.localizedDescription)
    @unknown default:
      return consentFailure(code: -1, message: "Unrecognized outcome")
    }
  }

  @objc public func loadRewardedAd(_ adUnitIdentifier: String,
                                   resolve: @escaping (Any?) -> Void,
                                   reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = Int(adUnitIdentifier) else {
        reject("EzoicAds", "Invalid adUnitIdentifier: \(adUnitIdentifier)", nil)
        return
      }
      if self.rewardedAds[id] != nil || self.loadingRewarded.contains(id) {
        reject("EzoicAds", "An ad is already loaded/loading for ad unit \(adUnitIdentifier)", nil)
        return
      }
      self.loadingRewarded.insert(id)
      EzoicRewardedAd.load(adUnitIdentifier: id) { [weak self] result in
        guard let self = self else { return }
        self.onMain {
          self.loadingRewarded.remove(id)
          switch result {
          case .success(let ad):
            ad.delegate = self
            self.rewardedAds[id] = ad
            resolve(nil)
          case .failure(let error):
            reject("EzoicAds", error.localizedDescription, Self.loadError(error))
          }
        }
      }
    }
  }

  @objc public func showRewardedAd(_ adUnitIdentifier: String,
                                 rewardName: String?,
                                 resolve: @escaping (Any?) -> Void,
                                 reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = Int(adUnitIdentifier), let ad = self.rewardedAds[id] else {
        reject("EzoicAds", "Rewarded ad not loaded for \(adUnitIdentifier)", nil)
        return
      }
      if self.pendingShows[id] != nil {
        reject("EzoicAds", "A show is already in progress for ad unit \(adUnitIdentifier)", nil)
        return
      }
      self.pendingShows[id] = PendingRewardShow(resolve: resolve, reject: reject)
      ad.show(from: nil, rewardName: rewardName) { [weak self] reward in
        self?.onMain { self?.pendingShows[id]?.reward = reward }
      }
    }
  }

  @objc public func destroyRewardedAd(_ adUnitIdentifier: String,
                                      resolve: @escaping (Any?) -> Void) {
    onMain { [weak self] in
      // A presenting ad is released by its dismiss / failed-to-present delegate call.
      if let self = self, let id = Int(adUnitIdentifier), self.pendingShows[id] == nil,
         let ad = self.rewardedAds.removeValue(forKey: id) {
        ad.delegate = nil
        ad.destroy()
      }
      resolve(nil)
    }
  }

  private func emit(_ ad: EzoicRewardedAd, _ type: String, _ extra: [String: Any] = [:]) {
    var body: [String: Any] = [
      "adUnitIdentifier": String(ad.adUnitIdentifier),
      "type": type
    ]
    for (key, value) in extra { body[key] = value }
    eventEmitter?("EzoicRewardedAdEvent", body)
  }

  @objc public func loadInterstitialAd(_ adUnitIdentifier: String,
                                       resolve: @escaping (Any?) -> Void,
                                       reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = Int(adUnitIdentifier) else {
        reject("EzoicAds", "Invalid adUnitIdentifier: \(adUnitIdentifier)", nil)
        return
      }
      if self.interstitialAds[id] != nil || self.loadingInterstitial.contains(id) {
        reject("EzoicAds", "An ad is already loaded/loading for ad unit \(adUnitIdentifier)", nil)
        return
      }
      self.loadingInterstitial.insert(id)
      EzoicInterstitialAd.load(adUnitIdentifier: id) { [weak self] result in
        guard let self = self else { return }
        self.onMain {
          self.loadingInterstitial.remove(id)
          switch result {
          case .success(let ad):
            ad.delegate = self
            self.interstitialAds[id] = ad
            resolve(nil)
          case .failure(let error):
            reject("EzoicAds", error.localizedDescription, Self.loadError(error))
          }
        }
      }
    }
  }

  @objc public func showInterstitialAd(_ adUnitIdentifier: String,
                                       resolve: @escaping (Any?) -> Void,
                                       reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = Int(adUnitIdentifier), let ad = self.interstitialAds[id] else {
        reject("EzoicAds", "Interstitial ad not loaded for \(adUnitIdentifier)", nil)
        return
      }
      if self.pendingInterstitialShows[id] != nil {
        reject("EzoicAds", "A show is already in progress for ad unit \(adUnitIdentifier)", nil)
        return
      }
      self.pendingInterstitialShows[id] = PendingInterstitialShow(resolve: resolve, reject: reject)
      // Native show(from:) has no completion handler, so the show promise is
      // settled from the delegate (dismiss = resolve, failed-to-present = reject).
      // Presenting from nil lets GMA use the application's top view controller.
      ad.show(from: nil)
    }
  }

  @objc public func destroyInterstitialAd(_ adUnitIdentifier: String,
                                          resolve: @escaping (Any?) -> Void) {
    onMain { [weak self] in
      if let self = self, let id = Int(adUnitIdentifier), self.pendingInterstitialShows[id] == nil,
         let ad = self.interstitialAds.removeValue(forKey: id) {
        ad.delegate = nil
        ad.destroy()
      }
      resolve(nil)
    }
  }

  private func emitInterstitial(_ ad: EzoicInterstitialAd, _ type: String, _ extra: [String: Any] = [:]) {
    var body: [String: Any] = [
      "adUnitIdentifier": String(ad.adUnitIdentifier),
      "type": type
    ]
    for (key, value) in extra { body[key] = value }
    eventEmitter?("EzoicInterstitialAdEvent", body)
  }

  // MARK: - Instream video

  /// Converts a bridge `Double` ad unit id to a native `Int`, rejecting NaN,
  /// infinite, and out-of-`Int` ids. `Number("abc")` on the JS side arrives as
  /// NaN, and `Int(Double.nan)` traps; likewise `Int(1e20)` traps even though
  /// 1e20 is finite, so the upper bound must be checked before the `Int(...)`
  /// conversion. Bounded to `Int32.max` and requires >= 1 to match Android's
  /// rejection of ids <= 0.
  private func instreamId(_ adUnitIdentifier: Double,
                          _ reject: (String, String, NSError?) -> Void) -> Int? {
    guard adUnitIdentifier.isFinite,
          adUnitIdentifier >= 1,
          adUnitIdentifier <= Double(Int32.max) else {
      reject("EzoicAds", "Invalid adUnitIdentifier: \(adUnitIdentifier)", nil)
      return nil
    }
    return Int(adUnitIdentifier)
  }

  @objc public func loadInstreamAd(_ adUnitIdentifier: Double,
                                   contentUrl: String?,
                                   resolve: @escaping (Any?) -> Void,
                                   reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = self.instreamId(adUnitIdentifier, reject) else { return }
      // Reject overlapping loads: the native load silently no-ops while an
      // earlier one is in flight, which would hang this promise forever.
      if self.pendingInstreamLoads[id] != nil {
        reject("EzoicAds", "An instream ad is already loading for ad unit \(id)", nil)
        return
      }
      // Create-or-reuse: instream is multi-use, so a repeat load on the same id
      // reuses the existing native controller (preserving its tag state).
      let ad: EzoicInstreamAd
      if let existing = self.instreamAds[id] {
        ad = existing
      } else {
        ad = EzoicInstreamAd(adUnitId: id)
        self.instreamAds[id] = ad
      }
      // Register the pending holder BEFORE calling load: early validation
      // failures deliver the delegate callback synchronously.
      self.pendingInstreamLoads[id] = PendingInstreamLoad(resolve: resolve, reject: reject)
      ad.load(contentUrl: contentUrl, delegate: self)
    }
  }

  @objc public func getInstreamNextAdTagUrl(_ adUnitIdentifier: Double,
                                            resolve: @escaping (Any?) -> Void,
                                            reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = self.instreamId(adUnitIdentifier, reject) else { return }
      // Native getNextAdTagUrl returns nil once the waterfall is exhausted,
      // before a successful load, or after destroy — surface that as JS null.
      resolve(self.instreamAds[id]?.getNextAdTagUrl())
    }
  }

  @objc public func reportInstreamImpression(_ adUnitIdentifier: Double,
                                             revenueUsd: NSNumber?,
                                             resolve: @escaping (Any?) -> Void,
                                             reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = self.instreamId(adUnitIdentifier, reject) else { return }
      self.instreamAds[id]?.reportImpression(revenueUsd: revenueUsd?.doubleValue)
      resolve(nil)
    }
  }

  @objc public func destroyInstreamAd(_ adUnitIdentifier: Double,
                                      resolve: @escaping (Any?) -> Void,
                                      reject: @escaping (String, String, NSError?) -> Void) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard let id = self.instreamId(adUnitIdentifier, reject) else { return }
      // Native suppresses load callbacks once destroyed, so settle any pending
      // load's promise here first or it hangs forever.
      if let pending = self.pendingInstreamLoads.removeValue(forKey: id), !pending.settled {
        pending.settled = true
        pending.reject("EzoicAds", "Instream ad was destroyed while loading", nil)
      }
      self.instreamAds.removeValue(forKey: id)?.destroy()
      resolve(nil)
    }
  }

  /// Module teardown parity with Android's `EzoicAdsModule.invalidate`: settle
  /// every pending instream load with an error and destroy every instream
  /// controller and loaded full-screen ad so no promise hangs and no native
  /// resource leaks.
  @objc public func invalidate() {
    onMain { [weak self] in
      guard let self = self else { return }
      for (_, pending) in self.pendingInstreamLoads where !pending.settled {
        pending.settled = true
        pending.reject("EzoicAds", "Module was destroyed while loading", nil)
      }
      self.pendingInstreamLoads.removeAll()
      for (_, ad) in self.instreamAds {
        ad.destroy()
      }
      self.instreamAds.removeAll()
      for (_, ad) in self.rewardedAds {
        ad.delegate = nil
        ad.destroy()
      }
      self.rewardedAds.removeAll()
      for (_, ad) in self.interstitialAds {
        ad.delegate = nil
        ad.destroy()
      }
      self.interstitialAds.removeAll()
    }
  }
}

// MARK: - EzoicRewardedAdDelegate

extension EzoicAdsImpl: EzoicRewardedAdDelegate {

  public func rewardedAdDidPresent(_ rewardedAd: EzoicRewardedAd) {
    emit(rewardedAd, "shown")
  }

  public func rewardedAd(_ rewardedAd: EzoicRewardedAd, didFailToPresentWithError error: EzoicError) {
    emit(rewardedAd, "failedToShow", ["message": error.localizedDescription, "code": error.code])
    let id = rewardedAd.adUnitIdentifier
    rewardedAds.removeValue(forKey: id)
    if let pending = pendingShows.removeValue(forKey: id) {
      pending.reject("EzoicAds", error.localizedDescription, error as NSError)
    }
  }

  public func rewardedAdDidRecordImpression(_ rewardedAd: EzoicRewardedAd) {
    emit(rewardedAd, "impression")
  }

  public func rewardedAdDidRecordClick(_ rewardedAd: EzoicRewardedAd) {
    emit(rewardedAd, "clicked")
  }

  public func rewardedAd(_ rewardedAd: EzoicRewardedAd, userDidEarn reward: EzoicReward) {
    emit(rewardedAd, "reward", ["rewardType": reward.type, "rewardAmount": reward.amount])
    pendingShows[rewardedAd.adUnitIdentifier]?.reward = reward
  }

  public func rewardedAdDidDismiss(_ rewardedAd: EzoicRewardedAd) {
    emit(rewardedAd, "dismissed")
    let id = rewardedAd.adUnitIdentifier
    rewardedAds.removeValue(forKey: id)
    if let pending = pendingShows.removeValue(forKey: id) {
      let reward = pending.reward
      let result: [String: Any] = [
        "earned": reward != nil,
        "type": reward?.type ?? "",
        "amount": reward?.amount ?? 0
      ]
      pending.resolve(result)
    }
  }
}

// MARK: - EzoicInterstitialAdDelegate

extension EzoicAdsImpl: EzoicInterstitialAdDelegate {

  public func interstitialAdDidPresent(_ interstitialAd: EzoicInterstitialAd) {
    emitInterstitial(interstitialAd, "shown")
  }

  public func interstitialAd(_ interstitialAd: EzoicInterstitialAd, didFailToPresentWithError error: EzoicError) {
    emitInterstitial(interstitialAd, "failedToShow", ["message": error.localizedDescription, "code": error.code])
    let id = interstitialAd.adUnitIdentifier
    interstitialAds.removeValue(forKey: id)
    if let pending = pendingInterstitialShows.removeValue(forKey: id) {
      pending.reject("EzoicAds", error.localizedDescription, error as NSError)
    }
  }

  public func interstitialAdDidRecordImpression(_ interstitialAd: EzoicInterstitialAd) {
    emitInterstitial(interstitialAd, "impression")
  }

  public func interstitialAdDidRecordClick(_ interstitialAd: EzoicInterstitialAd) {
    emitInterstitial(interstitialAd, "clicked")
  }

  public func interstitialAdDidDismiss(_ interstitialAd: EzoicInterstitialAd) {
    emitInterstitial(interstitialAd, "dismissed")
    let id = interstitialAd.adUnitIdentifier
    interstitialAds.removeValue(forKey: id)
    if let pending = pendingInterstitialShows.removeValue(forKey: id) {
      pending.resolve(nil)
    }
  }
}

// MARK: - EzoicInstreamAdDelegate

extension EzoicAdsImpl: EzoicInstreamAdDelegate {

  // Delegate callbacks arrive on main (see `onMain`), matching the rewarded /
  // interstitial extensions which touch shared state directly. Removal happens
  // only inside the not-yet-settled branch (settled-conditional removal) so a
  // stale callback can't evict a newer load's holder after destroy→reload.
  public func instreamAd(_ instreamAd: EzoicInstreamAd, didReceiveAdTag adTagUrl: String) {
    let id = instreamAd.adUnitId
    // Identity check: after destroy->reload for this id, a late callback from
    // the destroyed controller must not settle the newer load's promise.
    guard self.instreamAds[id] === instreamAd else { return }
    guard let pending = pendingInstreamLoads[id], !pending.settled else { return }
    pending.settled = true
    pendingInstreamLoads.removeValue(forKey: id)
    pending.resolve(adTagUrl)
  }

  public func instreamAd(_ instreamAd: EzoicInstreamAd, didFailToLoadWithError error: EzoicError) {
    let id = instreamAd.adUnitId
    // Identity check: after destroy->reload for this id, a late callback from
    // the destroyed controller must not settle the newer load's promise.
    guard self.instreamAds[id] === instreamAd else { return }
    guard let pending = pendingInstreamLoads[id], !pending.settled else { return }
    pending.settled = true
    pendingInstreamLoads.removeValue(forKey: id)
    pending.reject("EzoicAds", error.localizedDescription, Self.loadError(error))
  }
}
