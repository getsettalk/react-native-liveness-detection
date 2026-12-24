import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// Reads a camera frame with Apple's Vision framework.
///
/// Vision has no "smiling" or "eyes open" score, so both are measured on the
/// outline of the eyes and the mouth and compared with how this very person
/// looked in the last few seconds.
final class FaceAnalyzer {
  private var eyes = Recent()
  private var mouth = Recent()
  private var corners = Recent()

  /// `buffer` is upright and not mirrored.
  func analyze(_ buffer: CVPixelBuffer) throws -> FaceFrame {
    let light = Self.brightness(buffer)
    let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])

    // Revision 3 gives head angles in degrees instead of 45° steps.
    let find = VNDetectFaceRectanglesRequest()
    find.revision = VNDetectFaceRectanglesRequestRevision3
    try handler.perform([find])
    let found = find.results ?? []
    guard let face = found.max(by: { $0.boundingBox.height < $1.boundingBox.height }) else {
      return FaceFrame(faces: 0, light: light)
    }
    // Someone small in the background doesn't count.
    let near = found.filter { $0.boundingBox.height > face.boundingBox.height * 0.5 }.count

    // Finds the face again by itself: the outlines are much better than when
    // it is given the box from above.
    let outline = VNDetectFaceLandmarksRequest()
    try handler.perform([outline])
    let landmarks = outline.results?.max { $0.boundingBox.height < $1.boundingBox.height }?.landmarks

    let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
    var frame = FaceFrame(
      faces: near,
      centerX: face.boundingBox.midX,
      centerY: 1 - face.boundingBox.midY,
      height: face.boundingBox.height,
      yaw: Self.yaw(face, landmarks, size),
      pitch: (face.pitch?.doubleValue ?? 0) * 180 / .pi,
      light: light
    )

    // From the side both measures mean nothing.
    if near == 1, frame.lookingAhead, let landmarks {
      if let left = Self.shape(landmarks.leftEye, size), let right = Self.shape(landmarks.rightEye, size) {
        let open = max(left.height / left.width, right.height / right.width)
        eyes.add(open)
        // Eyes are open most of the time: a high value is "open" for this person.
        if let usual = eyes.value(at: 0.8), usual > 0 {
          frame.eyesOpen = Self.scale(open / usual, from: 0.5, to: 0.85)
        }
        let apart = hypot(left.center.x - right.center.x, left.center.y - right.center.y)
        if let lips = Self.shape(landmarks.outerLips, size), apart > 0 {
          let width = lips.width / apart
          let lift = lips.lift / apart
          mouth.add(width)
          corners.add(lift)
          // A smile makes the mouth wider and pulls its corners up: low values are "neutral".
          if let usual = mouth.value(at: 0.2), let usualLift = corners.value(at: 0.2), usual > 0 {
            frame.smile = Self.scale(width / usual - 1 + 1.5 * (lift - usualLift), from: 0, to: 0.45)
          }
        }
      }
    }
    return frame
  }

  /// Degrees, + = towards the person's own left (the right side of an unmirrored picture).
  private static func yaw(_ face: VNFaceObservation, _ landmarks: VNFaceLandmarks2D?, _ size: CGSize) -> Double {
    let angle = abs(face.yaw?.doubleValue ?? 0) * 180 / .pi
    // Which way: the tip of the nose moves to the side the face turns to.
    guard let nose = shape(landmarks?.nose, size), let contour = shape(landmarks?.faceContour, size) else {
      return angle
    }
    return nose.center.x >= contour.center.x ? angle : -angle
  }

  private struct Shape {
    let center: CGPoint
    /// Between the two points farthest apart, whatever the tilt of the head.
    let width: Double
    /// Across that line.
    let height: Double
    /// How far the two ends are above the middle of the shape.
    let lift: Double
  }

  private static func shape(_ region: VNFaceLandmarkRegion2D?, _ size: CGSize) -> Shape? {
    guard let points = region?.pointsInImage(imageSize: size), points.count > 2 else { return nil }
    var a = points[0]
    var b = points[1]
    var width = 0.0
    for (i, p) in points.enumerated() {
      for q in points[(i + 1)...] where hypot(p.x - q.x, p.y - q.y) > width {
        width = hypot(p.x - q.x, p.y - q.y)
        a = p
        b = q
      }
    }
    guard width > 0 else { return nil }
    if b.x < a.x { swap(&a, &b) }
    let across = points.map { ((b.x - a.x) * ($0.y - a.y) - (b.y - a.y) * ($0.x - a.x)) / width }
    return Shape(
      center: CGPoint(
        x: (points.map(\.x).min()! + points.map(\.x).max()!) / 2,
        y: (points.map(\.y).min()! + points.map(\.y).max()!) / 2
      ),
      width: width,
      height: across.max()! - across.min()!,
      lift: -(across.max()! + across.min()!) / 2
    )
  }

  private static func scale(_ value: Double, from low: Double, to high: Double) -> Double {
    min(1, max(0, (value - low) / (high - low)))
  }

  /// Average brightness, from every 16th pixel of every 16th row.
  static func brightness(_ buffer: CVPixelBuffer) -> Int {
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard CVPixelBufferGetPlaneCount(buffer) > 0, let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else {
      return 128
    }
    let bytes = base.assumingMemoryBound(to: UInt8.self)
    let row = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
    var sum = 0
    var count = 0
    for y in stride(from: 0, to: CVPixelBufferGetHeightOfPlane(buffer, 0), by: 16) {
      for x in stride(from: 0, to: CVPixelBufferGetWidthOfPlane(buffer, 0), by: 16) {
        sum += Int(bytes[y * row + x])
        count += 1
      }
    }
    return count == 0 ? 128 : sum / count
  }
}

/// The last few seconds of one measurement.
private struct Recent {
  private var values: [Double] = []

  mutating func add(_ value: Double) {
    values.append(value)
    if values.count > 90 { values.removeFirst() }
  }

  /// 0 = the lowest, 1 = the highest; nil until there is enough to compare with.
  func value(at place: Double) -> Double? {
    guard values.count >= 5 else { return nil }
    return values.sorted()[Int(Double(values.count - 1) * place)]
  }
}
