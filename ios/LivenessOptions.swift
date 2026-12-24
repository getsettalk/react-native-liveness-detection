import UIKit

/// The options from JavaScript, which has already checked and completed them.
struct LivenessOptions {
  let steps: [String]
  let texts: [String: String]
  let manualCaptureAfter: TimeInterval
  let turnAngle: Double
  let maxPhotoSize: Double
  let photoQuality: Double
  let brightScreen: Bool
  let haptics: Bool
  let showStepCounter: Bool
  private let theme: [String: NSNumber]

  init?(_ options: NSDictionary) {
    guard
      let steps = options["steps"] as? [String], !steps.isEmpty,
      let texts = options["texts"] as? [String: String],
      let theme = options["theme"] as? [String: NSNumber]
    else { return nil }
    func number(_ key: String) -> Double { (options[key] as? NSNumber)?.doubleValue ?? 0 }
    func flag(_ key: String) -> Bool { (options[key] as? NSNumber)?.boolValue ?? true }
    self.steps = steps
    self.texts = texts
    self.theme = theme
    manualCaptureAfter = number("manualCaptureAfter") / 1000
    turnAngle = number("turnAngle")
    maxPhotoSize = number("maxPhotoSize")
    photoQuality = number("photoQuality")
    brightScreen = flag("brightScreen")
    haptics = flag("haptics")
    showStepCounter = flag("showStepCounter")
  }

  func text(_ key: String) -> String { texts[key] ?? "" }

  /// Colours arrive as 0xAARRGGBB, signed or unsigned.
  func color(_ key: String) -> UIColor {
    let argb = UInt32(truncatingIfNeeded: theme[key]?.int64Value ?? 0xFF00_0000)
    func part(_ shift: UInt32) -> CGFloat { CGFloat((argb >> shift) & 0xFF) / 255 }
    return UIColor(red: part(16), green: part(8), blue: part(0), alpha: part(24))
  }
}
