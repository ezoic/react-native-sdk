import UIKit
import EzoicAdsSDKBinary

@objc public protocol EzoicBannerHostViewDelegate: AnyObject {
  func bannerDidLoad()
  func bannerDidFail(_ message: String, code: Int)
  func bannerDidChangeSize(_ width: Double, height: Double)
  func bannerDidRecordImpression()
  func bannerDidRecordClick()
  func bannerWillPresentScreen()
  func bannerDidDismissScreen()
}

/// The banner's superview. The native SDK offers only sizes that fit its
/// superview's height, unless that height is 0. With `autoHeight` the host has the
/// height of the last creative, so one short ad would keep every refresh that
/// short; the slot is 0 tall then and must still pass touches to the banner.
private final class BannerSlotView: UIView {
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { true }
}

/// Hosts one native `EzoicBannerView` for the Fabric component view. The host
/// loads exactly once: a prop change or a recycled component view gets a fresh
/// host (see `EzoicBannerViewComponentView.mm`), the same lifecycle as
/// `EzoicOutstreamAdHostView`.
@objc public class EzoicBannerHostView: UIView, EzoicBannerViewDelegate {

  @objc public weak var hostDelegate: EzoicBannerHostViewDelegate?
  @objc public var collapseOnNoFill: Bool = true {
    didSet { banner?.collapseOnNoFill = collapseOnNoFill }
  }
  // Read by the native view when a load starts, so both are set before loadAd.
  @objc public var lazyLoadEnabled: Bool = true {
    didSet { banner?.lazyLoadEnabled = lazyLoadEnabled }
  }
  @objc public var automaticSizesEnabled: Bool = true {
    didSet { banner?.automaticSizesEnabled = automaticSizesEnabled }
  }
  @objc public var autoHeight: Bool = false {
    didSet { if autoHeight != oldValue { applySlotHeight() } }
  }
  private let slot = BannerSlotView()
  private lazy var fullHeight = slot.heightAnchor.constraint(equalTo: heightAnchor)
  private lazy var noHeight = slot.heightAnchor.constraint(equalToConstant: 0)
  private var banner: EzoicBannerView?
  private var adUnitId: Int = 0
  private var sizes: [String] = []
  private var loadStarted = false

  /// Stores the ad unit id and requested sizes. The load is NOT started here —
  /// the Fabric component view calls `startLoad()` from `finalizeUpdates`, once
  /// the event emitter is attached, so a synchronous failure (SDK not yet
  /// initialized on a cold start) still reaches JS as `onError`.
  @objc public func configure(adUnitIdentifier: String, size: String) {
    self.adUnitId = Int(adUnitIdentifier) ?? 0
    self.sizes = size.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  }

  /// Builds the native banner, wires its delegate BEFORE `loadAd`, and loads
  /// once. A second call is a no-op; the guard survives repeated
  /// `finalizeUpdates` calls.
  @objc public func startLoad() {
    if loadStarted { return }
    loadStarted = true

    let view = EzoicBannerView(adUnitIdentifier: adUnitId)
    view.collapseOnNoFill = collapseOnNoFill
    view.lazyLoadEnabled = lazyLoadEnabled
    view.automaticSizesEnabled = automaticSizesEnabled
    view.delegate = self
    slot.translatesAutoresizingMaskIntoConstraints = false
    view.translatesAutoresizingMaskIntoConstraints = false
    addSubview(slot)
    slot.addSubview(view)
    NSLayoutConstraint.activate([
      slot.leadingAnchor.constraint(equalTo: leadingAnchor),
      slot.trailingAnchor.constraint(equalTo: trailingAnchor),
      slot.centerYAnchor.constraint(equalTo: centerYAnchor),
      view.centerXAnchor.constraint(equalTo: slot.centerXAnchor),
      view.centerYAnchor.constraint(equalTo: slot.centerYAnchor),
    ])
    applySlotHeight()
    // Without lazy loading the native view measures its superview right away.
    layoutIfNeeded()
    banner = view
    // The native SDK never adds automatic sizes to a list, not even a list of one.
    switch sizes.count {
    case 0: view.loadAd()
    case 1: view.loadAd(size: sizes[0])
    default: view.loadAd(sizes: sizes)
    }
  }

  private func applySlotHeight() {
    guard slot.superview != nil else { return }
    (autoHeight ? fullHeight : noHeight).isActive = false
    (autoHeight ? noHeight : fullHeight).isActive = true
  }

  // MARK: - EzoicBannerViewDelegate
  public func bannerViewDidLoad(_ bannerView: EzoicBannerView) { hostDelegate?.bannerDidLoad() }
  public func bannerView(_ bannerView: EzoicBannerView, didFailToLoadWithError error: EzoicError) {
    // An extra load while one runs; the running load reports its own result.
    if error.code == ezoicLoadInProgressCode { return }
    hostDelegate?.bannerDidFail(error.localizedDescription, code: error.code)
  }
  public func bannerView(_ bannerView: EzoicBannerView, didChangeSize size: CGSize) {
    hostDelegate?.bannerDidChangeSize(Double(size.width), height: Double(size.height))
  }
  public func bannerViewDidRecordImpression(_ bannerView: EzoicBannerView) { hostDelegate?.bannerDidRecordImpression() }
  public func bannerViewDidRecordClick(_ bannerView: EzoicBannerView) { hostDelegate?.bannerDidRecordClick() }
  public func bannerViewWillPresentScreen(_ bannerView: EzoicBannerView) { hostDelegate?.bannerWillPresentScreen() }
  public func bannerViewDidDismissScreen(_ bannerView: EzoicBannerView) { hostDelegate?.bannerDidDismissScreen() }

  /// Tears down the native banner. Called by the component view when it
  /// discards this host (prop change, recycle) and again on `deinit`; safe to
  /// call multiple times.
  @objc public func destroy() {
    hostDelegate = nil
    banner?.destroy()
    banner = nil
  }

  deinit {
    destroy()
  }
}
