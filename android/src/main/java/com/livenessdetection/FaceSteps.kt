package com.livenessdetection

import kotlin.math.abs

/** What one camera frame shows. Positions and sizes are fractions of the upright, unmirrored frame. */
data class FaceFrame(
  val faces: Int,
  val centerX: Float = 0.5f,
  val centerY: Float = 0.5f,
  val height: Float = 0f,
  /** Head turn in degrees: + = towards the person's own left. */
  val yaw: Float = 0f,
  val pitch: Float = 0f,
  val eyesOpen: Float? = null,
  val smile: Float? = null,
  /** 0 (black) – 255. */
  val light: Int = 128,
)

/**
 * Decides, frame by frame, whether the person did what the current step asks.
 * An action only counts after a neutral face was seen first, so a still
 * picture of someone smiling or looking away doesn't pass.
 */
class FaceSteps(private val steps: List<String>, private val turnAngle: Float = 25f) {

  enum class Hint { NONE, NO_FACE, ONE_FACE, DARK, CLOSER, FARTHER, CENTER, HOLD, LOOK_AHEAD, OTHER_SIDE }

  /** [take] = keep this very frame as the photo of the step. */
  data class Result(val hint: Hint, val take: Boolean = false)

  var index = 0
    private set

  val current: String? get() = steps.getOrNull(index)
  val done: Boolean get() = index >= steps.size

  private var neutralSeen = false
  private var steadySince = 0L

  fun next() {
    index++
    neutralSeen = false
    steadySince = 0L
  }

  fun onFrame(f: FaceFrame, now: Long): Result {
    val step = current ?: return Result(Hint.NONE)
    val problem =
      when {
        f.light < DARK -> Hint.DARK
        f.faces == 0 -> Hint.NO_FACE
        f.faces > 1 -> Hint.ONE_FACE
        f.height < 0.30f -> Hint.CLOSER
        f.height > 0.80f -> Hint.FARTHER
        abs(f.centerX - 0.5f) > 0.17f || abs(f.centerY - 0.5f) > 0.18f -> Hint.CENTER
        else -> null
      }
    if (problem != null) {
      steadySince = 0L
      return Result(problem)
    }

    val ahead = abs(f.yaw) < 12f && abs(f.pitch) < 18f
    val eyesOpen = (f.eyesOpen ?: 1f) > 0.6f

    if (step == FRONT) {
      if (!ahead || !eyesOpen) {
        steadySince = 0L
        return Result(Hint.LOOK_AHEAD)
      }
      return heldFor(FRONT_HOLD_MS, now)
    }

    if (!neutralSeen) {
      if (ahead && eyesOpen && (f.smile ?: 0f) < 0.4f) neutralSeen = true
      return Result(if (neutralSeen) Hint.NONE else Hint.LOOK_AHEAD)
    }

    return when (step) {
      "blink" -> if (ahead && (f.eyesOpen ?: 1f) < 0.25f) heldFor(ACTION_HOLD_MS, now) else notYet()
      "smile" -> if (ahead && (f.smile ?: 0f) > 0.6f) heldFor(ACTION_HOLD_MS, now) else notYet()
      "turn_left" -> turned(f.yaw, now)
      "turn_right" -> turned(-f.yaw, now)
      else -> notYet()
    }
  }

  private fun turned(yaw: Float, now: Long): Result =
    when {
      yaw > turnAngle -> heldFor(ACTION_HOLD_MS, now)
      yaw < -turnAngle * 0.8f -> notYet(Hint.OTHER_SIDE)
      else -> notYet()
    }

  private fun heldFor(ms: Long, now: Long): Result {
    if (steadySince == 0L) steadySince = now
    return if (now - steadySince >= ms) Result(Hint.NONE, take = true) else Result(Hint.HOLD)
  }

  private fun notYet(hint: Hint = Hint.NONE): Result {
    steadySince = 0L
    return Result(hint)
  }

  companion object {
    const val FRONT = "front"
    private const val DARK = 45
    private const val FRONT_HOLD_MS = 900L
    private const val ACTION_HOLD_MS = 200L
  }
}
