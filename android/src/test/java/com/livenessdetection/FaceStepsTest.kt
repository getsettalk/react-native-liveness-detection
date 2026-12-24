package com.livenessdetection

import com.livenessdetection.FaceSteps.Hint
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FaceStepsTest {
  private val ahead = FaceFrame(faces = 1, height = 0.5f, eyesOpen = 0.95f, smile = 0.1f)
  private var clock = 1_000L

  /** Shows the same picture for a while; true when a photo is taken. */
  private fun FaceSteps.show(face: FaceFrame, ms: Long = 1_500): Boolean {
    val end = clock + ms
    while (clock <= end) {
      clock += 50
      if (onFrame(face, clock).take) return true
    }
    return false
  }

  private fun FaceSteps.hint(face: FaceFrame): Hint {
    clock += 50
    return onFrame(face, clock).hint
  }

  @Test
  fun goesThroughEveryStep() {
    val flow = FaceSteps(listOf("front", "blink", "smile", "turn_left", "turn_right"))
    val doing = listOf(ahead, ahead.copy(eyesOpen = 0.05f), ahead.copy(smile = 0.95f), ahead.copy(yaw = 32f), ahead.copy(yaw = -32f))
    doing.forEachIndexed { i, face ->
      if (i > 0) assertFalse("looking ahead is not ${flow.current}", flow.show(ahead))
      assertTrue("${flow.current}", flow.show(face))
      flow.next()
    }
    assertTrue(flow.done)
  }

  @Test
  fun aStillPictureDoesNotPass() {
    // Already smiling / turned from the first frame on: no neutral face, no photo.
    assertFalse(FaceSteps(listOf("smile")).show(ahead.copy(smile = 0.95f), 5_000))
    assertFalse(FaceSteps(listOf("turn_left")).show(ahead.copy(yaw = 32f), 5_000))
    assertFalse(FaceSteps(listOf("blink")).show(ahead.copy(eyesOpen = 0.05f), 5_000))
  }

  @Test
  fun frontNeedsASteadyFace() {
    val flow = FaceSteps(listOf("front"))
    assertFalse(flow.show(ahead, 500))
    assertEquals(Hint.NO_FACE, flow.hint(FaceFrame(faces = 0)))
    assertFalse(flow.show(ahead, 500))
    assertTrue(flow.show(ahead, 600))
  }

  @Test
  fun saysWhatIsWrong() {
    val flow = FaceSteps(listOf("front"))
    assertEquals(Hint.ONE_FACE, flow.hint(ahead.copy(faces = 2)))
    assertEquals(Hint.DARK, flow.hint(ahead.copy(light = 20)))
    assertEquals(Hint.CLOSER, flow.hint(ahead.copy(height = 0.2f)))
    assertEquals(Hint.FARTHER, flow.hint(ahead.copy(height = 0.9f)))
    assertEquals(Hint.CENTER, flow.hint(ahead.copy(centerX = 0.8f)))
    assertEquals(Hint.LOOK_AHEAD, flow.hint(ahead.copy(yaw = 20f)))
    val turn = FaceSteps(listOf("turn_left"))
    turn.show(ahead, 100)
    assertEquals(Hint.OTHER_SIDE, turn.hint(ahead.copy(yaw = -30f)))
  }
}
