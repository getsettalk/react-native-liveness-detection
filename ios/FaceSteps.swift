import Foundation

/// What one camera frame shows. Positions and sizes are fractions of the upright, unmirrored frame.
struct FaceFrame {
  var faces: Int
  var centerX: Double = 0.5
  var centerY: Double = 0.5
  var height: Double = 0
  /// Head turn in degrees: + = towards the person's own left.
  var yaw: Double = 0
  var pitch: Double = 0
  /// 1 = as open as usual for this person, 0 = closed.
  var eyesOpen: Double = 1
  /// 0 = neutral, 1 = a clear smile.
  var smile: Double = 0
  /// 0 (black) – 255.
  var light: Int = 128

  var lookingAhead: Bool { abs(yaw) < 12 && abs(pitch) < 25 }
}

/// Decides, frame by frame, whether the person did what the current step asks.
/// An action only counts after a neutral face was seen first, so a still
/// picture of someone smiling or looking away doesn't pass.
///
/// The same rules as FaceSteps.kt: keep the two in step.
final class FaceSteps {
  enum Hint: String {
    case none = ""
    case noFace = "no_face"
    case oneFace = "one_face"
    case dark
    case closer
    case farther
    case center
    case hold
    case lookAhead = "look_ahead"
    case otherSide = "other_side"
  }

  struct Result {
    var hint: Hint
    /// Keep this very frame as the photo of the step.
    var take = false
  }

  private static let dark = 45
  private static let frontHold: TimeInterval = 0.9
  private static let actionHold: TimeInterval = 0.2

  let steps: [String]
  private let turnAngle: Double
  private(set) var index = 0
  private var neutralSeen = false
  private var steadySince: TimeInterval?

  init(_ steps: [String], turnAngle: Double = 25) {
    self.steps = steps
    self.turnAngle = turnAngle
  }

  var current: String? { index < steps.count ? steps[index] : nil }
  var done: Bool { index >= steps.count }

  func next() {
    index += 1
    neutralSeen = false
    steadySince = nil
  }

  func onFrame(_ f: FaceFrame, now: TimeInterval) -> Result {
    guard let step = current else { return Result(hint: .none) }

    if let problem = problem(f) {
      steadySince = nil
      return Result(hint: problem)
    }
    let eyesOpen = f.eyesOpen > 0.6

    if step == "front" {
      guard f.lookingAhead && eyesOpen else {
        steadySince = nil
        return Result(hint: .lookAhead)
      }
      return held(for: Self.frontHold, now)
    }

    if !neutralSeen {
      neutralSeen = f.lookingAhead && eyesOpen && f.smile < 0.4
      return Result(hint: neutralSeen ? .none : .lookAhead)
    }

    switch step {
    case "blink": return f.lookingAhead && f.eyesOpen < 0.25 ? held(for: Self.actionHold, now) : notYet()
    case "smile": return f.lookingAhead && f.smile > 0.6 ? held(for: Self.actionHold, now) : notYet()
    case "turn_left": return turned(f.yaw, now)
    case "turn_right": return turned(-f.yaw, now)
    default: return notYet()
    }
  }

  private func problem(_ f: FaceFrame) -> Hint? {
    if f.light < Self.dark { return .dark }
    if f.faces == 0 { return .noFace }
    if f.faces > 1 { return .oneFace }
    if f.height < 0.30 { return .closer }
    if f.height > 0.80 { return .farther }
    if abs(f.centerX - 0.5) > 0.17 || abs(f.centerY - 0.5) > 0.18 { return .center }
    return nil
  }

  private func turned(_ yaw: Double, _ now: TimeInterval) -> Result {
    if yaw > turnAngle { return held(for: Self.actionHold, now) }
    return notYet(yaw < -turnAngle * 0.8 ? .otherSide : .none)
  }

  private func held(for time: TimeInterval, _ now: TimeInterval) -> Result {
    let since = steadySince ?? now
    steadySince = since
    return now - since >= time ? Result(hint: .none, take: true) : Result(hint: .hold)
  }

  private func notYet(_ hint: Hint = .none) -> Result {
    steadySince = nil
    return Result(hint: hint)
  }
}
