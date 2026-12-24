package com.livenessdetection

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.View
import android.widget.FrameLayout

/** A sheet with a face-shaped window onto the camera, and a ring that fills up step by step. */
class OvalView(
  context: Context,
  background: Int,
  private val ringColor: Int,
  private val okColor: Int,
  private val doneColor: Int,
) : View(context) {
  private val paper = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = background }
  private val ring =
    Paint(Paint.ANTI_ALIAS_FLAG).apply {
      style = Paint.Style.STROKE
      strokeCap = Paint.Cap.ROUND
      strokeWidth = 6 * resources.displayMetrics.density
    }
  private val shape = RectF()
  private val around = Path()
  private var ok = false
  private var progress = 0f

  fun set(ok: Boolean, progress: Float?) {
    val p = progress ?: this.progress
    if (ok == this.ok && p == this.progress) return
    this.ok = ok
    this.progress = p
    invalidate()
  }

  override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
    shape.set(w * 0.13f, h * 0.06f, w * 0.87f, h * 0.94f)
    around.reset()
    around.fillType = Path.FillType.EVEN_ODD
    around.addRect(-1f, -1f, w + 1f, h + 1f, Path.Direction.CW)
    around.addOval(shape, Path.Direction.CW)
  }

  override fun onDraw(canvas: Canvas) {
    canvas.drawPath(around, paper)
    ring.color = if (ok) okColor else ringColor
    canvas.drawOval(shape, ring)
    ring.color = doneColor
    if (progress > 0f) canvas.drawArc(shape, -90f, 360f * progress, false, ring)
  }
}

/** The biggest 3:4 box that fits, so the preview shows exactly the frame that is checked. */
class ThreeByFour(context: Context) : FrameLayout(context) {
  override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
    val (w, h) = box(r - l, b - t)
    val x = (r - l - w) / 2
    val y = (b - t - h) / 2
    for (i in 0 until childCount) getChildAt(i).layout(x, y, x + w, y + h)
  }

  override fun onMeasure(widthSpec: Int, heightSpec: Int) {
    val full = MeasureSpec.getSize(widthSpec) to MeasureSpec.getSize(heightSpec)
    val (w, h) = box(full.first, full.second)
    for (i in 0 until childCount) {
      getChildAt(i).measure(
        MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY),
        MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY),
      )
    }
    setMeasuredDimension(full.first, full.second)
  }

  private fun box(w: Int, h: Int): Pair<Int, Int> = if (w * 4 <= h * 3) w to w * 4 / 3 else h * 3 / 4 to h
}
