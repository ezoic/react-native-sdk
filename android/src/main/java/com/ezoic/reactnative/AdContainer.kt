package com.ezoic.reactnative

import android.content.Context
import android.view.View
import android.widget.FrameLayout
import com.facebook.react.views.view.ReactViewGroup
import kotlin.math.roundToInt

/**
 * Container for a native ad view. RN lays out only Yoga-managed views, so the
 * ad view added from native code must be measured and laid out here whenever it
 * or the Yoga box changes.
 */
open class AdContainer(context: Context) : FrameLayout(context) {
  /**
   * The box follows the height of the ad on screen. The native SDK offers only
   * sizes that fit the measured height, except in `WRAP_CONTENT` views, so
   * otherwise one short ad would keep every refresh that short.
   */
  var autoHeight: Boolean = false
    set(value) {
      field = value
      slot?.layoutParams = slotParams()
    }

  private var slot: AdSlot? = null

  private val measureAndLayout = Runnable {
    layoutNow()
    // The native lazy load checks visibility before a draw, and this layout
    // runs outside the frame's own pass, so ask for another frame.
    invalidate()
  }

  /** Replaces the content and lays it out: a lazy load starts only after that. */
  fun showAd(ad: View) {
    removeAllViews()
    slot = AdSlot(context).also {
      it.addView(ad)
      addView(it, slotParams())
    }
    layoutNow()
  }

  private fun layoutNow() {
    measure(
      MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
      MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY)
    )
    layout(left, top, right, bottom)
  }

  override fun requestLayout() {
    super.requestLayout()
    post(measureAndLayout)
  }

  // Attaching clears Android's laid-out flag and RN doesn't lay the view out
  // again when a list re-attaches a clipped row, so do it here.
  override fun onAttachedToWindow() {
    super.onAttachedToWindow()
    leaveLimitToSlot()
    requestLayout()
  }

  private fun slotParams() =
    LayoutParams(
      LayoutParams.MATCH_PARENT,
      if (autoHeight) LayoutParams.WRAP_CONTENT else LayoutParams.MATCH_PARENT
    )

  /**
   * Only the slot should limit the ad size. RN ignores layout params and its
   * views are `WRAP_CONTENT`, but a list that clips rows re-adds them with 0x0
   * params, so restore those too.
   */
  private fun leaveLimitToSlot() {
    var view: View? = this
    while (view != null) {
      val params = view.layoutParams
      if (view === this || (view.parent is ReactViewGroup && params?.width == 0 && params.height == 0)) {
        view.layoutParams = LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
      }
      view = view.parent as? View
    }
  }

  /**
   * Always fills the container. RN snaps edges to pixels, so at some densities a
   * 100 dp box is a pixel short and the native SDK drops a 100 dp ad: give that
   * pixel back.
   */
  private class AdSlot(context: Context) : FrameLayout(context) {
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) =
      super.onMeasure(wholeDp(widthMeasureSpec), wholeDp(heightMeasureSpec))

    private fun wholeDp(spec: Int): Int {
      val density = resources.displayMetrics.density
      val pixels = MeasureSpec.getSize(spec)
      val whole = ((pixels / density).roundToInt() * density).roundToInt()
      return MeasureSpec.makeMeasureSpec(if (whole == pixels + 1) whole else pixels, MeasureSpec.EXACTLY)
    }
  }
}
