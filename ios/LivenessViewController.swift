import CoreImage
import UIKit

/// Full-screen front camera for the check. Goes through the steps it is given,
/// keeps the very frame in which each one happened, and returns the photos.
/// No gallery, no video.
///
/// Unless manual capture is off, nobody gets stuck: when a step can't be
/// recognised, the photo is taken on a countdown and marked as not detected.
final class LivenessViewController: UIViewController {
  enum Outcome {
    case photos([[String: Any]], durationMs: Double)
    case failed(String)
  }

  typealias Progress = (_ type: String, _ step: String, _ index: Int, _ total: Int, _ hint: String) -> Void

  static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("liveness-detection")

  private let options: LivenessOptions
  private let onProgress: Progress
  private var onDone: ((Outcome) -> Void)?

  // Only used on the camera's queue.
  private enum Mode { case checking, takeNext, paused }
  private let flow: FaceSteps
  private let analyzer = FaceAnalyzer()
  private let images = CIContext()
  private var mode = Mode.paused

  // Only used on the main thread.
  private lazy var camera = LivenessCamera(
    onFrame: { [weak self] in self?.look(at: $0) },
    onError: { [weak self] code in DispatchQueue.main.async { self?.stop(code) } }
  )
  private var photos: [[String: Any]] = []
  private var step = 0
  private var counting = false
  private var lastHint = FaceSteps.Hint.none
  private var timers: [Timer] = []
  private var openedAt = Date()
  private var brightnessBefore: CGFloat?
  private var idleTimerBefore = false

  private let titleLabel = UILabel()
  private let hintLabel = UILabel()
  private let counterLabel = UILabel()
  private let takeAnyway = UIButton(type: .system)
  /// Turns until the first frame was looked at: opening the camera can take a moment.
  private let spinner = UIActivityIndicatorView(style: .large)
  private lazy var oval = OvalView(preview: camera.previewLayer, options: options)
  private let haptics = UINotificationFeedbackGenerator()

  init(options: LivenessOptions, onProgress: @escaping Progress, onDone: @escaping (Outcome) -> Void) {
    self.options = options
    self.onProgress = onProgress
    self.onDone = onDone
    flow = FaceSteps(options.steps, turnAngle: options.turnAngle)
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .fullScreen
    modalPresentationCapturesStatusBarAppearance = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
    traitCollection.userInterfaceIdiom == .pad ? .all : .portrait
  }

  override var preferredStatusBarStyle: UIStatusBarStyle {
    var white: CGFloat = 1
    options.color("background").getWhite(&white, alpha: nil)
    return white > 0.6 ? .darkContent : .lightContent
  }

  // MARK: Life

  override func viewDidLoad() {
    super.viewDidLoad()
    Self.deletePhotos()
    buildLayout()
    openedAt = Date()
    showStep()
    hintLabel.text = options.text("loading")
    spinner.startAnimating()
    camera.start()
    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(dimScreen), name: UIApplication.willResignActiveNotification, object: nil)
    center.addObserver(self, selector: #selector(lightScreen), name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    idleTimerBefore = UIApplication.shared.isIdleTimerDisabled
    UIApplication.shared.isIdleTimerDisabled = true
    lightScreen()
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    UIApplication.shared.isIdleTimerDisabled = idleTimerBefore
    dimScreen()
    // Closed from outside, e.g. by the app's own navigation.
    if isBeingDismissed { stop("cancelled") }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    if let orientation = view.window?.windowScene?.interfaceOrientation { camera.updateRotation(orientation) }
  }

  /// Bright screen: a light background doubles as a lamp for the face.
  @objc private func lightScreen() {
    guard options.brightScreen, brightnessBefore == nil, onDone != nil, let screen = view.window?.screen else { return }
    brightnessBefore = screen.brightness
    screen.brightness = 1
  }

  @objc private func dimScreen() {
    guard let before = brightnessBefore else { return }
    (view.window?.screen ?? UIScreen.main).brightness = before
    brightnessBefore = nil
  }

  /// Ends the check without photos.
  func stop(_ code: String) {
    guard onDone != nil else { return }
    Self.deletePhotos()
    finish(.failed(code))
  }

  private func finish(_ outcome: Outcome) {
    guard let done = onDone else { return }
    onDone = nil
    timers.forEach { $0.invalidate() }
    camera.queue.async { self.mode = .paused }
    camera.stop()
    dimScreen()
    if presentingViewController != nil, !isBeingDismissed {
      dismiss(animated: true) { done(outcome) }
    } else {
      done(outcome)
    }
  }

  static func deletePhotos() {
    try? FileManager.default.removeItem(at: folder)
  }

  // MARK: Frames (on the camera's queue)

  private func look(at buffer: CVPixelBuffer) {
    switch mode {
    case .paused:
      return
    case .takeNext:
      keep(buffer, detected: false)
    case .checking:
      guard camera.canDetect else {
        mode = .paused
        DispatchQueue.main.async { self.countdown() }
        return
      }
      // A frame Vision can't read is skipped; the manual button is the way out.
      guard let face = try? analyzer.analyze(buffer) else { return }
      let result = flow.onFrame(face, now: ProcessInfo.processInfo.systemUptime)
      if result.take {
        keep(buffer, detected: true)
      } else {
        let index = flow.index
        DispatchQueue.main.async { if index == self.step { self.show(result.hint) } }
      }
    }
  }

  /// Saves this frame as the photo of the current step and moves on.
  private func keep(_ buffer: CVPixelBuffer, detected: Bool) {
    mode = .paused
    guard let step = flow.current else { return }
    var picture = CIImage(cvPixelBuffer: buffer)
    let scale = min(1, options.maxPhotoSize / max(picture.extent.width, picture.extent.height))
    if scale < 1 { picture = picture.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
    let area = picture.extent.integral
    let file = Self.folder.appendingPathComponent("\(UUID().uuidString).jpg")
    do {
      guard
        let image = images.createCGImage(picture, from: area),
        let data = UIImage(cgImage: image).jpegData(compressionQuality: options.photoQuality)
      else { throw CocoaError(.fileWriteUnknown) }
      try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
      try data.write(to: file)
      let photo: [String: Any] = [
        "step": step, "uri": file.absoluteString, "width": image.width, "height": image.height,
        "size": data.count, "detected": detected,
      ]
      DispatchQueue.main.async { self.stepDone(photo) }
    } catch {
      DispatchQueue.main.async { self.stop("camera_error") }
    }
  }

  // MARK: Steps (on the main thread)

  private func after(_ seconds: TimeInterval, _ action: @escaping () -> Void) {
    timers.append(Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in action() })
  }

  private func clearTimers() {
    timers.forEach { $0.invalidate() }
    timers = []
  }

  private func tell(_ type: String, _ hint: String = "") {
    onProgress(type, options.steps[step], step, options.steps.count, hint)
  }

  private func stepDone(_ photo: [String: Any]) {
    guard onDone != nil else { return }
    photos.append(photo)
    counting = false
    spinner.stopAnimating()
    clearTimers()
    tell("step_completed")
    if options.haptics { haptics.notificationOccurred(.success) }
    say(options.text("good"))
    hintLabel.text = " "
    takeAnyway.alpha = 0
    oval.set(ok: true, progress: Double(photos.count) / Double(options.steps.count))
    let duration = Date().timeIntervalSince(openedAt) * 1000
    after(0.9) { [weak self] in
      guard let self else { return }
      if self.photos.count == self.options.steps.count {
        self.finish(.photos(self.photos, durationMs: duration.rounded()))
      } else {
        self.step += 1
        self.showStep()
      }
    }
  }

  private func showStep() {
    say(options.text("step_\(options.steps[step])"))
    counterLabel.text = "\(step + 1) / \(options.steps.count)"
    hintLabel.text = " "
    lastHint = .none
    takeAnyway.alpha = 0
    oval.set(ok: false, progress: Double(step) / Double(options.steps.count))
    tell("step_started")
    let index = step
    camera.queue.async { [flow] in
      while flow.index < index { flow.next() }
      self.mode = .checking
    }
    if options.manualCaptureAfter > 0 {
      after(options.manualCaptureAfter) { [weak self] in
        guard let self, !self.counting else { return }
        self.takeAnyway.alpha = 1
      }
    }
  }

  private func show(_ hint: FaceSteps.Hint) {
    if spinner.isAnimating {
      spinner.stopAnimating()
      if !counting { hintLabel.text = " " }
    }
    guard !counting, onDone != nil, photos.count == step, hint != lastHint else { return }
    lastHint = hint
    // A space keeps the line's height, so nothing jumps.
    hintLabel.text = hint == .none ? " " : options.text("hint_\(hint.rawValue)")
    oval.set(ok: hint == .hold || hint == .none)
    if hint != .none {
      UIAccessibility.post(notification: .announcement, argument: hintLabel.text)
      tell("hint", hint.rawValue)
    }
  }

  private func say(_ text: String) {
    titleLabel.text = text
    UIAccessibility.post(notification: .announcement, argument: text)
  }

  /// 3, 2, 1: for when the phone can't tell what the face is doing.
  @objc private func countdown() {
    guard !counting, onDone != nil, photos.count == step else { return }
    counting = true
    spinner.stopAnimating()
    takeAnyway.alpha = 0
    camera.queue.async { self.mode = .paused }
    func tick(_ left: Int) {
      guard left > 0 else {
        camera.queue.async { self.mode = .takeNext }
        return
      }
      hintLabel.text = "\(left)"
      after(1) { tick(left - 1) }
    }
    tick(3)
  }

  // MARK: Layout

  private func buildLayout() {
    view.backgroundColor = options.color("background")
    let accent = options.color("accent")

    func style(_ label: UILabel, _ size: CGFloat, _ color: UIColor, lines: Int) {
      label.font = UIFontMetrics.default.scaledFont(
        for: .systemFont(ofSize: size, weight: .bold), maximumPointSize: size * 1.4)
      label.adjustsFontForContentSizeCategory = true
      label.textColor = color
      label.textAlignment = .center
      label.numberOfLines = lines
      label.adjustsFontSizeToFitWidth = true
      label.minimumScaleFactor = 0.7
      label.text = " "
    }
    style(titleLabel, 24, options.color("text"), lines: 2)
    style(hintLabel, 17, accent, lines: 2)
    style(counterLabel, 14, options.color("mutedText"), lines: 1)
    counterLabel.isHidden = !options.showStepCounter

    let close = UIButton(type: .system)
    close.setImage(
      UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)),
      for: .normal)
    close.tintColor = options.color("text")
    close.accessibilityLabel = options.text("close")
    close.accessibilityIdentifier = "liveness-close"
    close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

    var look = UIButton.Configuration.plain()
    look.title = options.text("take_anyway")
    look.baseForegroundColor = accent
    look.background.backgroundColor = accent.withAlphaComponent(0.08)
    look.background.strokeColor = accent.withAlphaComponent(0.2)
    look.background.strokeWidth = 1
    look.cornerStyle = .capsule
    look.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24)
    takeAnyway.configuration = look
    takeAnyway.alpha = 0
    takeAnyway.addTarget(self, action: #selector(countdown), for: .touchUpInside)

    spinner.color = accent

    let all = [close, counterLabel, titleLabel, oval, spinner, hintLabel, takeAnyway]
    for part in all {
      part.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(part)
    }
    for part in [titleLabel, hintLabel, takeAnyway] {
      part.setContentCompressionResistancePriority(.required, for: .vertical)
      part.setContentHuggingPriority(.required, for: .vertical)
    }
    let safe = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      close.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
      close.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
      close.widthAnchor.constraint(equalToConstant: 48),
      close.heightAnchor.constraint(equalToConstant: 48),
      counterLabel.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
      counterLabel.centerYAnchor.constraint(equalTo: close.centerYAnchor),

      titleLabel.topAnchor.constraint(equalTo: close.bottomAnchor, constant: 4),
      titleLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 24),
      titleLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -24),
      titleLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 60),

      oval.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
      oval.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
      oval.trailingAnchor.constraint(equalTo: safe.trailingAnchor),

      spinner.centerXAnchor.constraint(equalTo: oval.centerXAnchor),
      spinner.centerYAnchor.constraint(equalTo: oval.centerYAnchor),

      hintLabel.topAnchor.constraint(equalTo: oval.bottomAnchor, constant: 12),
      hintLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 24),
      hintLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -24),
      hintLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),

      takeAnyway.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 8),
      takeAnyway.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
      takeAnyway.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, constant: -32),
      takeAnyway.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -16),
    ])
  }

  @objc private func closeTapped() { stop("cancelled") }
}
