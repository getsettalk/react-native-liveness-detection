import UIKit

/// The camera picture behind a sheet with a face-shaped window, and a ring that
/// fills up step by step. Always 3:4, so it shows exactly the frame that is checked.
final class OvalView: UIView {
  private let preview: CALayer
  private let sheet = CAShapeLayer()
  private let ring = CAShapeLayer()
  private let filled = CAShapeLayer()
  private let ringColor: UIColor
  private let okColor: UIColor

  init(preview: CALayer, options: LivenessOptions) {
    self.preview = preview
    ringColor = options.color("ring")
    okColor = options.color("accent").withAlphaComponent(0.45)
    super.init(frame: .zero)
    preview.masksToBounds = true
    sheet.fillRule = .evenOdd
    sheet.fillColor = options.color("background").cgColor
    for line in [ring, filled] {
      line.fillColor = nil
      line.lineWidth = 6
      line.lineCap = .round
    }
    ring.strokeColor = ringColor.cgColor
    filled.strokeColor = options.color("success").cgColor
    filled.strokeEnd = 0
    [preview, sheet, ring, filled].forEach(layer.addSublayer)
    isAccessibilityElement = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  func set(ok: Bool, progress: Double? = nil) {
    ring.strokeColor = (ok ? okColor : ringColor).cgColor
    if let progress { filled.strokeEnd = progress }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let fits = min(bounds.width, bounds.height * 3 / 4)
    let box = CGRect(
      x: (bounds.width - fits) / 2, y: (bounds.height - fits * 4 / 3) / 2, width: fits, height: fits * 4 / 3
    )
    let oval = CGRect(
      x: box.minX + box.width * 0.13, y: box.minY + box.height * 0.06, width: box.width * 0.74,
      height: box.height * 0.88
    )
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    preview.frame = box
    let around = UIBezierPath(rect: box.insetBy(dx: -1, dy: -1))
    around.append(UIBezierPath(ovalIn: oval))
    sheet.path = around.cgPath
    ring.path = UIBezierPath(ovalIn: oval).cgPath
    filled.path = Self.fromTheTop(oval)
    CATransaction.commit()
  }

  /// Clockwise from 12 o'clock.
  private static func fromTheTop(_ oval: CGRect) -> CGPath {
    let circle = UIBezierPath(
      arcCenter: .zero, radius: 1, startAngle: -.pi / 2, endAngle: .pi * 3 / 2, clockwise: true
    )
    circle.apply(CGAffineTransform(scaleX: oval.width / 2, y: oval.height / 2))
    circle.apply(CGAffineTransform(translationX: oval.midX, y: oval.midY))
    return circle.cgPath
  }
}
