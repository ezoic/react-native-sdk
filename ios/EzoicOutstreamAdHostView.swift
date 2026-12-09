import UIKit
import EzoicAdsSDKBinary

/// Bridge protocol the Fabric component view implements to receive outstream
/// events. Mirrors `EzoicNativeAdHostViewDelegate` — the ObjC++ component view
/// forwards these onto the Fabric `_eventEmitter`.
@objc public protocol EzoicOutstreamAdHostViewDelegate: AnyObject {
  func outstreamAdDidLoad()
  func outstreamAdDidFail(_ message: String, code: Int)
  func outstreamAdDidChangeSize(_ width: Double, height: Double)
  func outstreamAdDidRecordImpression()
  func outstreamAdDidRecordClick()
  func outstreamAdWillPresentScreen()
  func outstreamAdDidDismissScreen()
}

/// Host `UIView` wrapping the native `EzoicOutstreamAdView`. Unlike the native
/// ad (which returns a `NativeAd` we build a template around), the native
/// outstream view renders itself (it attaches its own `AdManagerBannerView`),
/// so this host just embeds it edge-to-edge, wires the delegate before
/// `loadAd()`, and tears it down in `destroy()`.
///
/// Load is deferred to `startLoad()` (called from the component view's
/// `finalizeUpdates`) so the Fabric event emitter is attached before the native
/// SDK can fail synchronously (uninitialized) and emit `onError`.
@objc public class EzoicOutstreamAdHostView: UIView, EzoicOutstreamAdViewDelegate {

  @objc public weak var hostDelegate: EzoicOutstreamAdHostViewDelegate?

  @objc public var collapseOnNoFill: Bool = true {
    didSet { outstreamView?.collapseOnNoFill = collapseOnNoFill }
  }

  private var adUnitId: Int = 0
  private var outstreamView: EzoicOutstreamAdView?
  private var loadStarted = false

  /// Stores the ad unit id. The load is NOT started here — the Fabric
  /// component view calls `startLoad()` from `finalizeUpdates`.
  @objc public func configure(adUnitIdentifier: String) {
    self.adUnitId = Int(adUnitIdentifier) ?? 0
  }

  /// Builds the native outstream view, wires its delegate BEFORE `loadAd()`,
  /// embeds it edge-to-edge, and loads once. A second call is a no-op; the
  /// guard survives repeated `finalizeUpdates` calls.
  @objc public func startLoad() {
    if loadStarted { return }
    loadStarted = true

    let view = EzoicOutstreamAdView(adUnitIdentifier: adUnitId)
    view.collapseOnNoFill = collapseOnNoFill
    // Delegate before loadAd so no early lifecycle callback is missed.
    view.delegate = self
    view.translatesAutoresizingMaskIntoConstraints = false
    addSubview(view)
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: topAnchor),
      view.leadingAnchor.constraint(equalTo: leadingAnchor),
      view.trailingAnchor.constraint(equalTo: trailingAnchor),
      view.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    self.outstreamView = view
    view.loadAd()
  }

  // MARK: - EzoicOutstreamAdViewDelegate
  public func outstreamViewDidLoad(_ outstreamView: EzoicOutstreamAdView) {
    hostDelegate?.outstreamAdDidLoad()
  }
  public func outstreamView(_ outstreamView: EzoicOutstreamAdView, didFailToLoadWithError error: EzoicError) {
    // An extra load while one runs; the running load reports its own result.
    if error.code == ezoicLoadInProgressCode { return }
    hostDelegate?.outstreamAdDidFail(error.localizedDescription, code: error.code)
  }
  public func outstreamView(_ outstreamView: EzoicOutstreamAdView, didChangeSize size: CGSize) {
    hostDelegate?.outstreamAdDidChangeSize(Double(size.width), height: Double(size.height))
  }
  public func outstreamViewDidRecordImpression(_ outstreamView: EzoicOutstreamAdView) {
    hostDelegate?.outstreamAdDidRecordImpression()
  }
  public func outstreamViewDidRecordClick(_ outstreamView: EzoicOutstreamAdView) {
    hostDelegate?.outstreamAdDidRecordClick()
  }
  public func outstreamViewWillPresentScreen(_ outstreamView: EzoicOutstreamAdView) {
    hostDelegate?.outstreamAdWillPresentScreen()
  }
  public func outstreamViewDidDismissScreen(_ outstreamView: EzoicOutstreamAdView) {
    hostDelegate?.outstreamAdDidDismissScreen()
  }

  /// Tears down the native outstream view. Called by the component view when
  /// it discards this host (prop change, recycle) and again on `deinit`; safe
  /// to call multiple times.
  @objc public func destroy() {
    hostDelegate = nil
    outstreamView?.destroy()
    outstreamView = nil
  }

  deinit {
    destroy()
  }
}
