import AVFoundation
import UIKit

/// What the TurboModule (LivenessDetection.mm) calls.
@objcMembers
public final class LivenessChecker: NSObject {
  private static let messages = [
    "cancelled": "The liveness check was closed",
    "busy": "A liveness check is already open",
    "no_camera": "This device has no front camera",
    "camera_error": "The camera could not be used",
    "permission_denied": "The camera permission is missing",
    "invalid_options": "The options are not complete",
    "missing_usage_description":
      "Add NSCameraUsageDescription to your app's Info.plist: iOS closes apps that use the camera without it",
  ]

  // Only used on the main thread.
  private var starting = false
  private weak var screen: LivenessViewController?

  public var isAvailable: Bool { LivenessCamera.exists }

  private var hasUsageDescription: Bool {
    let text = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String
    return !(text ?? "").isEmpty
  }

  public var cameraPermission: String {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: return "granted"
    case .notDetermined: return "undetermined"
    default: return "blocked"  // iOS asks only once.
    }
  }

  public func requestCameraPermission(
    _ resolve: @escaping (String) -> Void, reject: @escaping (String, String) -> Void
  ) {
    guard hasUsageDescription else { return fail("missing_usage_description", reject) }
    AVCaptureDevice.requestAccess(for: .video) { _ in resolve(self.cameraPermission) }
  }

  public func start(
    _ options: NSDictionary,
    progress: @escaping (NSDictionary) -> Void,
    resolve: @escaping (NSDictionary) -> Void,
    reject: @escaping (String, String) -> Void
  ) {
    DispatchQueue.main.async { [self] in
      guard !starting, screen == nil else { return fail("busy", reject) }
      guard let options = LivenessOptions(options) else { return fail("invalid_options", reject) }
      guard hasUsageDescription else { return fail("missing_usage_description", reject) }
      guard isAvailable else { return fail("no_camera", reject) }
      guard cameraPermission == "granted" else { return fail("permission_denied", reject) }
      guard let top = Self.topViewController() else {
        return reject("camera_error", "The app is not on screen")
      }
      starting = true
      let screen = LivenessViewController(
        options: options,
        onProgress: { type, step, index, total, hint in
          progress(["type": type, "step": step, "index": index, "total": total, "hint": hint])
        },
        onDone: { [weak self] outcome in
          self?.starting = false
          self?.screen = nil
          switch outcome {
          case let .photos(photos, durationMs): resolve(["photos": photos, "durationMs": durationMs])
          case let .failed(code): self?.fail(code, reject)
          }
        }
      )
      self.screen = screen
      top.present(screen, animated: true)
    }
  }

  public func cancel() {
    DispatchQueue.main.async { self.screen?.stop("cancelled") }
  }

  public func clearPhotos() {
    LivenessViewController.deletePhotos()
  }

  private func fail(_ code: String, _ reject: (String, String) -> Void) {
    reject(code, Self.messages[code] ?? code)
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first
    var top = window?.rootViewController
    while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
    return top
  }
}
