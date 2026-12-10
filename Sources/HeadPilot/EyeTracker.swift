import AVFoundation
import Vision
import HeadPilotCore

/// Reads how open each eye is from the Mac's camera, using Apple's Vision face landmarks.
/// Frames are analyzed in memory and dropped right away: nothing is saved or sent.
final class EyeTracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Status: String {
        case off = "Camera off"
        case needsPermission = "Camera access needed"
        case denied = "Camera access denied"
        case noCamera = "No camera found"
        case searching = "Looking for your face"
        case tracking = "Tracking your eyes"
    }

    /// Called on the main queue with each analyzed frame.
    var onSample: ((EyeSample) -> Void)?
    var onStatus: ((Status) -> Void)?
    private(set) var status: Status = .off {
        didSet { if status != oldValue { let s = status; DispatchQueue.main.async { self.onStatus?(s) } } }
    }

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "headpilot.eyes")
    private var configured = false
    private var running = false

    func start() {
        guard !running else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            queue.async { self.configureAndRun() }
        case .notDetermined:
            status = .needsPermission
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { self.queue.async { self.configureAndRun() } } else { self.status = .denied }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        running = false
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            self.status = .off
        }
    }

    private func configureAndRun() {
        if !configured {
            session.beginConfiguration()
            session.sessionPreset = .vga640x480    // plenty for eyes, and light on battery
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                session.commitConfiguration()
                status = .noCamera
                return
            }
            session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            configured = true
        }
        running = true
        status = .searching
        session.startRunning()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard running, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up).perform([request])

        // The biggest face is the person at the Mac.
        let face = request.results?.max { $0.boundingBox.width < $1.boundingBox.width }
        var sample = EyeSample(time: time, left: nil, right: nil)
        if let face, let lm = face.landmarks, let l = lm.leftEye, let r = lm.rightEye {
            sample.left = Self.aspectRatio(l, face.boundingBox)
            sample.right = Self.aspectRatio(r, face.boundingBox)
            status = .tracking
        } else {
            status = .searching
        }
        DispatchQueue.main.async { self.onSample?(sample) }
    }

    /// Eye height ÷ width. Points are normalized to the face box, so scale both axes back to the image.
    private static func aspectRatio(_ region: VNFaceLandmarkRegion2D, _ box: CGRect) -> Double? {
        let pts = region.normalizedPoints
        guard pts.count >= 4 else { return nil }
        let xs = pts.map { Double($0.x) * box.width }, ys = pts.map { Double($0.y) * box.height }
        let w = (xs.max()! - xs.min()!), h = (ys.max()! - ys.min()!)
        return w > 0 ? h / w : nil
    }
}
