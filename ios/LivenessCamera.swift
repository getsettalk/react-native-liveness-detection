import AVFoundation
import UIKit

/// Upright, unmirrored frames from the front camera.
/// In the simulator, which has no camera: a drawn placeholder.
final class LivenessCamera: NSObject {
  /// The camera's own queue. Frames arrive here one at a time.
  let queue = DispatchQueue(label: "livenessdetection.camera")
  /// False in the simulator: there is no face to find.
  let canDetect: Bool
  /// What the person sees, mirrored.
  let previewLayer: CALayer

  private let onFrame: (CVPixelBuffer) -> Void
  private let onError: (String) -> Void

#if targetEnvironment(simulator)

  private var timer: DispatchSourceTimer?

  init(onFrame: @escaping (CVPixelBuffer) -> Void, onError: @escaping (String) -> Void) {
    self.onFrame = onFrame
    self.onError = onError
    canDetect = false
    previewLayer = CALayer()
    super.init()
  }

  static var exists: Bool { true }

  func start() {
    let picture = Self.placeholder()
    previewLayer.contents = picture.cgImage
    guard let buffer = Self.buffer(picture) else { return onError("camera_error") }
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now(), repeating: 0.1)
    timer.setEventHandler { [weak self] in self?.onFrame(buffer) }
    timer.resume()
    self.timer = timer
  }

  func stop() {
    timer?.cancel()
    timer = nil
  }

  func updateRotation(_ orientation: UIInterfaceOrientation) {}

  private static func placeholder() -> UIImage {
    let size = CGSize(width: 960, height: 1280)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor(white: 0.82, alpha: 1).setFill()
      context.fill(CGRect(origin: .zero, size: size))
      UIColor(white: 0.62, alpha: 1).setFill()
      context.cgContext.fillEllipse(in: CGRect(x: 330, y: 330, width: 300, height: 380))
      context.cgContext.fillEllipse(in: CGRect(x: 180, y: 760, width: 600, height: 700))
      let text = "Simulator: no camera" as NSString
      text.draw(
        at: CGPoint(x: 250, y: 200),
        withAttributes: [.font: UIFont.boldSystemFont(ofSize: 46), .foregroundColor: UIColor.darkGray]
      )
    }
  }

  private static func buffer(_ image: UIImage) -> CVPixelBuffer? {
    guard let picture = CIImage(image: image) else { return nil }
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(
      nil, Int(picture.extent.width), Int(picture.extent.height),
      kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer
    )
    if let buffer { CIContext().render(picture, to: buffer) }
    return buffer
  }

#else

  private let session = AVCaptureSession()
  private let output = AVCaptureVideoDataOutput()
  private var device: AVCaptureDevice?
  private var observers: [NSObjectProtocol] = []
  /// AVCaptureDevice.RotationCoordinator, iOS 17 and later.
  private var rotation: AnyObject?

  init(onFrame: @escaping (CVPixelBuffer) -> Void, onError: @escaping (String) -> Void) {
    self.onFrame = onFrame
    self.onError = onError
    canDetect = true
    let layer = AVCaptureVideoPreviewLayer(session: session)
    layer.videoGravity = .resizeAspectFill
    previewLayer = layer
    super.init()
  }

  private static func front() -> AVCaptureDevice? {
    AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
      ?? AVCaptureDevice.DiscoverySession(
        deviceTypes: [.builtInTrueDepthCamera, .builtInUltraWideCamera], mediaType: .video, position: .front
      ).devices.first
  }

  static var exists: Bool { front() != nil }

  func start() {
    observe()
    queue.async { [self] in
      guard let device = Self.front() else { return onError("no_camera") }
      guard let input = try? AVCaptureDeviceInput(device: device) else { return onError("camera_error") }
      self.device = device

      session.beginConfiguration()
      output.alwaysDiscardsLateVideoFrames = true
      output.videoSettings = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
      ]
      guard session.canAddInput(input), session.canAddOutput(output) else {
        session.commitConfiguration()
        return onError("camera_error")
      }
      session.addInput(input)
      session.addOutput(output)
      chooseFormat(device)
      output.setSampleBufferDelegate(self, queue: queue)
      session.commitConfiguration()

      DispatchQueue.main.async { [weak self] in self?.setUpRotation(device) }
      session.startRunning()
    }
  }

  func stop() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    queue.async { [session] in
      if session.isRunning { session.stopRunning() }
    }
  }

  /// 4:3 like the window on screen, and just big enough for a clear photo.
  private func chooseFormat(_ device: AVCaptureDevice) {
    let formats = device.formats.filter { format in
      let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
      return size.width * 3 == size.height * 4 && size.width >= 1280
        && format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 24 }
    }
    let smallest = formats.min {
      CMVideoFormatDescriptionGetDimensions($0.formatDescription).width
        < CMVideoFormatDescriptionGetDimensions($1.formatDescription).width
    }
    if let smallest, (try? device.lockForConfiguration()) != nil {
      session.sessionPreset = .inputPriority
      device.activeFormat = smallest
      device.unlockForConfiguration()
    } else if session.canSetSessionPreset(.photo) {
      session.sessionPreset = .photo
    }
  }

  private func observe() {
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: nil) { [weak self] note in
        guard let self else { return }
        // The media services were restarted: just go on.
        if (note.userInfo?[AVCaptureSessionErrorKey] as? AVError)?.code == .mediaServicesWereReset {
          self.queue.async { self.session.startRunning() }
        } else {
          self.onError("camera_error")
        }
      }
    )
  }

  // MARK: Rotation (iPads, foldables and phones held upside down)

  private func setUpRotation(_ device: AVCaptureDevice) {
    if #available(iOS 17.0, *) {
      rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
    }
    updateRotation(previewLayer.window?.windowScene?.interfaceOrientation ?? .portrait)
  }

  /// On the main thread, whenever the screen may have turned.
  func updateRotation(_ orientation: UIInterfaceOrientation) {
    guard device != nil, let preview = (previewLayer as? AVCaptureVideoPreviewLayer)?.connection else { return }
    if #available(iOS 17.0, *), let rotation = rotation as? AVCaptureDevice.RotationCoordinator {
      let angle = rotation.videoRotationAngleForHorizonLevelPreview
      if preview.isVideoRotationAngleSupported(angle) { preview.videoRotationAngle = angle }
      queue.async { [output] in
        guard let connection = output.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        Self.unmirror(connection)
      }
    } else {
      let video: AVCaptureVideoOrientation
      switch orientation {
      case .landscapeLeft: video = .landscapeLeft
      case .landscapeRight: video = .landscapeRight
      case .portraitUpsideDown: video = .portraitUpsideDown
      default: video = .portrait
      }
      if preview.isVideoOrientationSupported { preview.videoOrientation = video }
      queue.async { [output] in
        guard let connection = output.connection(with: .video) else { return }
        if connection.isVideoOrientationSupported { connection.videoOrientation = video }
        Self.unmirror(connection)
      }
    }
  }

  private static func unmirror(_ connection: AVCaptureConnection) {
    guard connection.isVideoMirroringSupported else { return }
    connection.automaticallyAdjustsVideoMirroring = false
    connection.isVideoMirrored = false
  }

#endif
}

#if !targetEnvironment(simulator)
extension LivenessCamera: AVCaptureVideoDataOutputSampleBufferDelegate {
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
  ) {
    // The very first frames can come before the rotation is set: they lie on their side.
    guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer), !connection.automaticallyAdjustsVideoMirroring
    else { return }
    onFrame(buffer)
  }
}

private extension CALayer {
  /// The window this layer is shown in.
  var window: UIWindow? {
    var layer: CALayer? = self
    while let current = layer {
      if let view = current.delegate as? UIView { return view.window }
      layer = current.superlayer
    }
    return nil
  }
}
#endif
