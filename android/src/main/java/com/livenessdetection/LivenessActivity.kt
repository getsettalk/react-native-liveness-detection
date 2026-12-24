package com.livenessdetection

import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Size
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.CameraState
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.core.graphics.ColorUtils
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetector
import com.google.mlkit.vision.face.FaceDetectorOptions
import java.io.File
import java.lang.ref.WeakReference
import java.util.UUID
import java.util.concurrent.Executor
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import kotlin.math.max

/**
 * Full-screen front camera for the face check. Goes through the steps it is
 * given ("front" first), keeps the very frame in
 * which each one happened, and returns the photos. No gallery, no video.
 *
 * Unless manual capture is off, nobody gets stuck: if the face detector isn't
 * there (no Play services, no download) or a step can't be recognised, the
 * photo is taken on a countdown and marked as not detected.
 */
class LivenessActivity : AppCompatActivity() {

  private lateinit var flow: FaceSteps
  private lateinit var steps: List<String>
  private lateinit var preview: PreviewView
  private lateinit var oval: OvalView
  private lateinit var title: TextView
  private lateinit var hint: TextView
  private lateinit var counter: TextView
  private lateinit var takeAnyway: Button
  /** Turns until the first frame was looked at: opening the camera can take seconds. */
  private lateinit var spinner: ProgressBar

  private val ui = Handler(Looper.getMainLooper())
  private val worker: ExecutorService = Executors.newSingleThreadExecutor()
  /** Results can still arrive after the screen closed: drop them instead of crashing. */
  private val background = Executor {
    try {
      worker.execute(it)
    } catch (_: RejectedExecutionException) {}
  }
  private var detector: FaceDetector? = null
  private var detectorWorked = false
  private var openedAt = 0L

  private val photos = ArrayList<Bundle>()
  private var lastHint = FaceSteps.Hint.NONE

  /** A frame is being saved, or the short pause between two steps is on. */
  private var paused = false
  private var finished = false

  /** Take the next frame whatever it shows. */
  @Volatile private var takeNext = false
  private var counting = false

  private val texts by lazy { intent.getBundleExtra(IN_TEXTS) ?: Bundle() }
  private val theme by lazy { intent.getBundleExtra(IN_THEME) ?: Bundle() }

  /** 0 = the photo is never taken without detection. */
  private val manualAfter by lazy { intent.getLongExtra(IN_MANUAL_AFTER, 0) }

  private fun text(key: String) = texts.getString(key).orEmpty()

  private fun color(key: String) = theme.getInt(key, Color.BLACK)

  private fun tell(type: String, hint: String = "") {
    onProgress?.invoke(type, steps.getOrElse(flow.index) { "" }, flow.index, steps.size, hint)
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    steps = intent.getStringArrayListExtra(IN_STEPS).orEmpty()
    // Reopened by Android after the app was killed: nobody waits for the result any more.
    if (savedInstanceState != null || steps.isEmpty()) {
      finish()
      return
    }
    flow = FaceSteps(steps, intent.getFloatExtra(IN_TURN_ANGLE, 25f))
    folder(this).deleteRecursively()
    open = WeakReference(this)

    // Bright screen: the light background doubles as a lamp for the face.
    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    if (intent.getBooleanExtra(IN_BRIGHT, true)) {
      window.attributes = window.attributes.apply { screenBrightness = 1f }
    }
    WindowCompat.setDecorFitsSystemWindows(window, false)
    WindowCompat.getInsetsController(window, window.decorView).apply {
      val light = ColorUtils.calculateLuminance(color("background")) > 0.5
      isAppearanceLightStatusBars = light
      isAppearanceLightNavigationBars = light
    }
    setContentView(buildLayout())
    onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
      override fun handleOnBackPressed() = stop("cancelled")
    })

    detector =
      try {
        FaceDetection.getClient(
          FaceDetectorOptions.Builder()
            .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST)
            .setClassificationMode(FaceDetectorOptions.CLASSIFICATION_MODE_ALL)
            .setMinFaceSize(0.2f)
            .build()
        )
      } catch (_: Exception) {
        null
      }
    openedAt = SystemClock.elapsedRealtime()
    showStep()
    hint.text = text("loading")
    startCamera()
  }

  // ── Camera ──────────────────────────────────────────────────────────────

  private fun startCamera() {
    val future = ProcessCameraProvider.getInstance(this)
    future.addListener({
      if (isFinishing || isDestroyed) return@addListener
      try {
        val provider = future.get()
        if (!provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)) {
          stop("no_camera")
          return@addListener
        }
        val shape = AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY
        val previewCase =
          Preview.Builder()
            .setResolutionSelector(ResolutionSelector.Builder().setAspectRatioStrategy(shape).build())
            .build()
            .also { it.surfaceProvider = preview.surfaceProvider }
        val frames =
          ImageAnalysis.Builder()
            .setResolutionSelector(
              ResolutionSelector.Builder()
                .setAspectRatioStrategy(shape)
                .setResolutionStrategy(
                  ResolutionStrategy(Size(1280, 960), ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER)
                )
                .build()
            )
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
            .also { it.setAnalyzer(background, ::analyze) }
        provider.unbindAll()
        val camera = provider.bindToLifecycle(this, CameraSelector.DEFAULT_FRONT_CAMERA, previewCase, frames)
        camera.cameraInfo.cameraState.observe(this) { state ->
          // Recoverable errors (another app has the camera) clear by themselves.
          if (state.error?.type == CameraState.ErrorType.CRITICAL) stop("camera_error")
        }
      } catch (_: Exception) {
        stop("camera_error")
      }
    }, ContextCompat.getMainExecutor(this))
  }

  /** On the worker thread, one frame at a time. */
  @androidx.annotation.OptIn(androidx.camera.core.ExperimentalGetImage::class)
  private fun analyze(frame: ImageProxy) {
    val media = frame.image
    val finder = detector
    if (takeNext || finder == null || media == null) {
      frame.use {
        if (takeNext) {
          takeNext = false
          keep(it, false)
        }
      }
      if (finder == null) ui.post { noDetector() }
      return
    }
    val turned = frame.imageInfo.rotationDegrees
    val upright = if (turned % 180 == 0) Size(frame.width, frame.height) else Size(frame.height, frame.width)
    val light = brightness(frame)
    finder
      .process(InputImage.fromMediaImage(media, turned))
      .addOnSuccessListener(background) { faces ->
        detectorWorked = true
        val face = faces.maxByOrNull { it.boundingBox.height() }
        // Someone small in the background doesn't count.
        val near = faces.count { it.boundingBox.height() > (face?.boundingBox?.height() ?: 0) * 0.5f }
        val eyes = listOfNotNull(face?.leftEyeOpenProbability, face?.rightEyeOpenProbability)
        onFace(
          frame,
          if (face == null) FaceFrame(faces = 0, light = light)
          else
            FaceFrame(
              faces = near,
              centerX = face.boundingBox.exactCenterX() / upright.width,
              centerY = face.boundingBox.exactCenterY() / upright.height,
              height = face.boundingBox.height().toFloat() / upright.height,
              yaw = face.headEulerAngleY,
              pitch = face.headEulerAngleX,
              eyesOpen = if (eyes.isEmpty()) null else eyes.max(),
              smile = face.smilingProbability,
              light = light,
            ),
        )
      }
      .addOnFailureListener(background) {
        // Usually: the detector is still downloading. Don't wait for ever.
        if (!detectorWorked && SystemClock.elapsedRealtime() - openedAt > DETECTOR_WAIT_MS) ui.post { noDetector() }
        else if (!detectorWorked) ui.post { if (!counting && !paused) hint.text = text("loading") }
      }
      .addOnCompleteListener(background) { frame.close() }
  }

  /** Still on the worker thread; the frame is open until this returns. */
  private fun onFace(frame: ImageProxy, face: FaceFrame) {
    synchronized(this) {
      if (paused || finished || counting) return
      val result = flow.onFrame(face, SystemClock.elapsedRealtime())
      if (result.take) {
        keep(frame, true)
        return
      }
      ui.post { if (!paused && !counting) showHint(result.hint) }
    }
  }

  /** Average brightness of the frame, from every 16th pixel of every 16th row. */
  private fun brightness(frame: ImageProxy): Int {
    val plane = frame.planes[0]
    val bytes = plane.buffer
    var sum = 0L
    var n = 0
    for (y in 0 until frame.height step 16) {
      for (x in 0 until frame.width step 16) {
        val at = y * plane.rowStride + x * plane.pixelStride
        if (at < bytes.limit()) {
          sum += bytes.get(at).toInt() and 0xFF
          n++
        }
      }
    }
    return if (n == 0) 128 else (sum / n).toInt()
  }

  /** Saves this frame as the photo of the current step and moves on. */
  private fun keep(frame: ImageProxy, sawIt: Boolean) {
    synchronized(this) {
      if (paused || finished) return
      paused = true
    }
    try {
      val raw = frame.toBitmap()
      val scale = minOf(1f, intent.getIntExtra(IN_MAX_SIZE, 1280) / max(raw.width, raw.height).toFloat())
      val matrix = Matrix().apply {
        postScale(scale, scale)
        postRotate(frame.imageInfo.rotationDegrees.toFloat())
      }
      val upright = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
      val file = File(folder(this).apply { mkdirs() }, "${UUID.randomUUID()}.jpg")
      file.outputStream().use { upright.compress(Bitmap.CompressFormat.JPEG, intent.getIntExtra(IN_QUALITY, 88), it) }
      val photo =
        Bundle().apply {
          putString("path", file.absolutePath)
          putInt("width", upright.width)
          putInt("height", upright.height)
          putLong("size", file.length())
          putBoolean("detected", sawIt)
        }
      ui.post { stepDone(photo) }
    } catch (_: Exception) {
      ui.post { stop("camera_error") }
    }
  }

  // ── Steps ───────────────────────────────────────────────────────────────

  private fun stepDone(photo: Bundle) {
    if (isFinishing) return
    photo.putString("step", steps[flow.index])
    photos.add(photo)
    tell("step_completed")
    counting = false
    spinner.visibility = View.GONE
    ui.removeCallbacksAndMessages(null)
    if (intent.getBooleanExtra(IN_HAPTICS, true)) oval.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
    title.text = text("good")
    hint.text = ""
    takeAnyway.visibility = View.INVISIBLE
    oval.set(ok = true, progress = photos.size / steps.size.toFloat())
    ui.postDelayed({
      synchronized(this) { flow.next() }
      if (flow.done) {
        finished = true
        setResult(
          RESULT_OK,
          Intent()
            .putParcelableArrayListExtra(OUT_PHOTOS, photos)
            .putExtra(OUT_DURATION, SystemClock.elapsedRealtime() - openedAt - BETWEEN_STEPS_MS),
        )
        finish()
      } else {
        showStep()
        synchronized(this) { paused = false }
      }
    }, BETWEEN_STEPS_MS)
  }

  private fun showStep() {
    title.text = text("step_${flow.current}")
    counter.text = "${flow.index + 1} / ${steps.size}"
    hint.text = ""
    takeAnyway.visibility = View.INVISIBLE
    oval.set(ok = false, progress = flow.index / steps.size.toFloat())
    lastHint = FaceSteps.Hint.NONE
    tell("step_started")
    if (manualAfter > 0) ui.postDelayed({ if (!counting) takeAnyway.visibility = View.VISIBLE }, manualAfter)
  }

  /** This phone has no face detector, or it didn't arrive in time. */
  private fun noDetector() {
    if (manualAfter > 0) countdown() else stop("detector_unavailable")
  }

  /** 3, 2, 1: for when the phone can't tell what the face is doing. */
  private fun countdown() {
    if (counting || paused || finished) return
    counting = true
    spinner.visibility = View.GONE
    takeAnyway.visibility = View.INVISIBLE
    fun tick(left: Int) {
      if (left == 0) {
        takeNext = true
        return
      }
      hint.text = left.toString()
      ui.postDelayed({ tick(left - 1) }, 1000)
    }
    tick(3)
  }

  private fun showHint(h: FaceSteps.Hint) {
    spinner.visibility = View.GONE
    val new = if (h == FaceSteps.Hint.NONE) "" else text("hint_${h.name.lowercase()}")
    if (hint.text != new) hint.text = new
    if (h != lastHint) {
      lastHint = h
      if (h != FaceSteps.Hint.NONE) tell("hint", h.name.lowercase())
    }
    oval.set(ok = h == FaceSteps.Hint.HOLD || h == FaceSteps.Hint.NONE, progress = null)
  }

  fun stop(why: String) {
    if (finished) return
    finished = true
    folder(this).deleteRecursively()
    setResult(RESULT_CANCELED, Intent().putExtra(OUT_ERROR, why))
    finish()
  }

  override fun onDestroy() {
    ui.removeCallbacksAndMessages(null)
    worker.execute { detector?.close() }
    worker.shutdown()
    if (open?.get() === this) open = null
    super.onDestroy()
  }

  // ── Layout ──────────────────────────────────────────────────────────────

  private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

  private fun buildLayout(): View {
    fun label(size: Float, color: Int, bold: Boolean) =
      TextView(this).apply {
        textSize = size
        setTextColor(color)
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
      }

    val accent = color("accent")
    counter =
      label(14f, color("mutedText"), true).apply {
        if (!intent.getBooleanExtra(IN_COUNTER, true)) visibility = View.INVISIBLE
      }
    val close =
      TextView(this).apply {
        text = "✕"
        textSize = 22f
        setTextColor(color("text"))
        gravity = Gravity.CENTER
        contentDescription = text("close")
        isClickable = true
        isFocusable = true
        setOnClickListener { stop("cancelled") }
      }
    val top =
      FrameLayout(this).apply {
        addView(close, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.START or Gravity.CENTER_VERTICAL))
        addView(counter, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
      }
    title =
      label(24f, color("text"), true).apply {
        minLines = 2
        accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_ASSERTIVE
      }
    hint =
      label(17f, accent, true).apply {
        minLines = 2
        accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
      }
    preview =
      PreviewView(this).apply {
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FILL_CENTER
        // Black until the first picture otherwise.
        setBackgroundColor(color("ring"))
      }
    oval =
      OvalView(
        this,
        background = color("background"),
        ringColor = color("ring"),
        okColor = ColorUtils.blendARGB(color("background"), accent, 0.45f),
        doneColor = color("success"),
      )
    spinner = ProgressBar(this).apply { indeterminateTintList = ColorStateList.valueOf(accent) }
    val camera =
      ThreeByFour(this).apply {
        addView(preview, FrameLayout.LayoutParams(-1, -1))
        addView(oval, FrameLayout.LayoutParams(-1, -1))
        // Every child gets the size of the picture, so the spinner needs a box of its own.
        addView(
          FrameLayout(context).apply { addView(spinner, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.CENTER)) }
        )
      }
    takeAnyway =
      Button(this).apply {
        text = text("take_anyway")
        isAllCaps = false
        textSize = 16f
        setTextColor(accent)
        stateListAnimator = null
        backgroundTintList = null
        background =
          GradientDrawable().apply {
            cornerRadius = dp(24).toFloat()
            setColor(ColorUtils.setAlphaComponent(accent, 0x14))
            setStroke(dp(1), ColorUtils.setAlphaComponent(accent, 0x33))
          }
        setPadding(dp(24), 0, dp(24), 0)
        visibility = View.INVISIBLE
        setOnClickListener { countdown() }
      }

    return LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.CENTER_HORIZONTAL
      setBackgroundColor(color("background"))
      addView(top, LinearLayout.LayoutParams(-1, dp(56)))
      addView(title, LinearLayout.LayoutParams(-1, -2).apply { setMargins(dp(24), dp(4), dp(24), dp(8)) })
      addView(camera, LinearLayout.LayoutParams(-1, 0, 1f))
      addView(hint, LinearLayout.LayoutParams(-1, -2).apply { setMargins(dp(24), dp(12), dp(24), 0) })
      addView(takeAnyway, LinearLayout.LayoutParams(-2, dp(48)).apply { setMargins(0, dp(8), 0, dp(16)) })
      ViewCompat.setOnApplyWindowInsetsListener(this) { v, insets ->
        val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
        v.setPadding(bars.left, bars.top, bars.right, bars.bottom)
        insets
      }
    }
  }

  companion object {
    const val IN_STEPS = "steps"
    const val IN_TEXTS = "texts"
    const val IN_THEME = "theme"
    const val IN_MANUAL_AFTER = "manualCaptureAfter"
    const val IN_TURN_ANGLE = "turnAngle"
    const val IN_MAX_SIZE = "maxPhotoSize"
    const val IN_QUALITY = "photoQuality"
    const val IN_BRIGHT = "brightScreen"
    const val IN_HAPTICS = "haptics"
    const val IN_COUNTER = "showStepCounter"
    const val OUT_ERROR = "error"
    const val OUT_PHOTOS = "photos"
    const val OUT_DURATION = "durationMs"

    private const val DETECTOR_WAIT_MS = 15_000L
    private const val BETWEEN_STEPS_MS = 900L

    /** The screen that is open now, so it can be closed from JavaScript. */
    var open: WeakReference<LivenessActivity>? = null
      private set

    /** type, step, index, total, hint. */
    var onProgress: ((String, String, Int, Int, String) -> Unit)? = null

    fun folder(context: Context) = File(context.cacheDir, "liveness-detection")
  }
}
