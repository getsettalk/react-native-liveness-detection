package com.livenessdetection

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.BaseActivityEventListener
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReadableMap
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.mlkit.vision.face.FaceDetection

/** Opens the camera screen ([LivenessActivity]) and hands back the photos it took. */
class LivenessDetectionModule(reactContext: ReactApplicationContext) :
  NativeLivenessDetectionSpec(reactContext) {

  private var pending: Promise? = null

  private val results =
    object : BaseActivityEventListener() {
      override fun onActivityResult(activity: Activity, requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST) return
        val promise = pending ?: return
        pending = null
        LivenessActivity.onProgress = null
        val photos =
          data?.let { IntentCompat.getParcelableArrayListExtra(it, LivenessActivity.OUT_PHOTOS, Bundle::class.java) }
        if (resultCode != Activity.RESULT_OK || photos == null) {
          val error = data?.getStringExtra(LivenessActivity.OUT_ERROR) ?: "cancelled"
          promise.reject(error, MESSAGES[error] ?: error)
          return
        }
        val list = Arguments.createArray()
        photos.forEach { photo ->
          list.pushMap(
            Arguments.createMap().apply {
              putString("step", photo.getString("step"))
              putString("uri", "file://${photo.getString("path")}")
              putInt("width", photo.getInt("width"))
              putInt("height", photo.getInt("height"))
              putDouble("size", photo.getLong("size").toDouble())
              putBoolean("detected", photo.getBoolean("detected"))
            }
          )
        }
        promise.resolve(
          Arguments.createMap().apply {
            putArray("photos", list)
            putDouble("durationMs", data.getLongExtra(LivenessActivity.OUT_DURATION, 0).toDouble())
          }
        )
      }
    }

  init {
    reactContext.addActivityEventListener(results)
  }

  /** JavaScript is reloading: nobody waits for the camera screen any more. */
  override fun invalidate() {
    reactApplicationContext.removeActivityEventListener(results)
    LivenessActivity.onProgress = null
    pending = null
    cancel()
    super.invalidate()
  }

  override fun isAvailable(): Boolean =
    reactApplicationContext.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_FRONT)

  override fun getCameraPermission(): String =
    if (allowed()) "granted" else "denied"

  /** JavaScript asks through PermissionsAndroid; this only reports the answer. */
  override fun requestCameraPermission(promise: Promise) = promise.resolve(getCameraPermission())

  private fun allowed() =
    ContextCompat.checkSelfPermission(reactApplicationContext, Manifest.permission.CAMERA) ==
      PackageManager.PERMISSION_GRANTED

  override fun prepare(promise: Promise) {
    if (BuildConfig.BUNDLED_MODEL) {
      promise.resolve(true)
      return
    }
    try {
      ModuleInstall.getClient(reactApplicationContext)
        .installModules(ModuleInstallRequest.newBuilder().addApi(FaceDetection.getClient()).build())
        .addOnSuccessListener { promise.resolve(it.areModulesAlreadyInstalled()) }
        .addOnFailureListener { promise.resolve(false) }
    } catch (_: Exception) {
      // No Play services on this phone.
      promise.resolve(false)
    }
  }

  override fun start(options: ReadableMap, promise: Promise) {
    // One check at a time, whatever thread the calls come from.
    synchronized(this) {
      if (pending != null) {
        promise.reject("busy", MESSAGES["busy"])
        return
      }
      pending = promise
    }
    try {
      val activity = checkNotNull(reactApplicationContext.currentActivity) { "The app is not on screen" }
      if (!isAvailable()) return fail("no_camera")
      if (!allowed()) return fail("permission_denied")
      LivenessActivity.onProgress = { type, step, index, total, hint ->
        emitOnProgress(
          Arguments.createMap().apply {
            putString("type", type)
            putString("step", step)
            putInt("index", index)
            putInt("total", total)
            putString("hint", hint)
          }
        )
      }
      activity.startActivityForResult(intent(activity, options), REQUEST)
    } catch (e: Exception) {
      fail("camera_error", e.message)
    }
  }

  private fun fail(code: String, message: String? = null) {
    LivenessActivity.onProgress = null
    pending?.reject(code, message ?: MESSAGES[code] ?: code)
    pending = null
  }

  private fun intent(activity: Activity, options: ReadableMap): Intent {
    val steps = requireNotNull(options.getArray("steps"))
    val texts = requireNotNull(options.getMap("texts"))
    val theme = requireNotNull(options.getMap("theme"))
    return Intent(activity, LivenessActivity::class.java)
      .putStringArrayListExtra(
        LivenessActivity.IN_STEPS,
        ArrayList((0 until steps.size()).mapNotNull { steps.getString(it) }),
      )
      .putExtra(
        LivenessActivity.IN_TEXTS,
        Bundle().apply { texts.toHashMap().forEach { (key, value) -> putString(key, value as? String) } },
      )
      .putExtra(
        LivenessActivity.IN_THEME,
        // Colours arrive as signed or unsigned 32-bit numbers.
        Bundle().apply {
          theme.toHashMap().forEach { (key, value) -> putInt(key, (value as Number).toLong().toInt()) }
        },
      )
      .putExtra(LivenessActivity.IN_MANUAL_AFTER, options.getDouble("manualCaptureAfter").toLong())
      .putExtra(LivenessActivity.IN_TURN_ANGLE, options.getDouble("turnAngle").toFloat())
      .putExtra(LivenessActivity.IN_MAX_SIZE, options.getInt("maxPhotoSize"))
      .putExtra(LivenessActivity.IN_QUALITY, (options.getDouble("photoQuality") * 100).toInt())
      .putExtra(LivenessActivity.IN_BRIGHT, options.getBoolean("brightScreen"))
      .putExtra(LivenessActivity.IN_HAPTICS, options.getBoolean("haptics"))
      .putExtra(LivenessActivity.IN_COUNTER, options.getBoolean("showStepCounter"))
  }

  override fun cancel() {
    val screen = LivenessActivity.open?.get() ?: return
    screen.runOnUiThread { screen.stop("cancelled") }
  }

  override fun clearPhotos(promise: Promise) {
    LivenessActivity.folder(reactApplicationContext).deleteRecursively()
    promise.resolve(null)
  }

  companion object {
    const val NAME = NativeLivenessDetectionSpec.NAME
    private const val REQUEST = 7461

    private val MESSAGES =
      mapOf(
        "cancelled" to "The liveness check was closed",
        "busy" to "A liveness check is already open",
        "no_camera" to "This device has no front camera",
        "camera_error" to "The camera could not be used",
        "permission_denied" to "The camera permission is missing",
        "detector_unavailable" to "The face detector is not available on this phone",
      )
  }
}
