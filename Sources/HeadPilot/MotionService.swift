import CoreMotion
import HeadPilotCore

/// Streams head motion from connected AirPods (AirPods Pro, AirPods 3+, AirPods Max, some Beats).
final class MotionService: NSObject, CMHeadphoneMotionManagerDelegate {
    enum Status: String {
        case starting = "Starting…"
        case waiting = "Waiting for AirPods"
        case connected = "AirPods connected"
        case disconnected = "AirPods disconnected"
        case notAuthorized = "Motion access denied"
        case unavailable = "Head tracking unavailable"
        case paused = "Paused"
    }

    private let manager = CMHeadphoneMotionManager()
    private(set) var status: Status = .starting { didSet { onStatus?(status) } }

    var onSample: ((MotionSample) -> Void)?
    var onStatus: ((Status) -> Void)?

    private(set) var isRunning = false

    func start() {
        guard !isRunning else { return }
        guard manager.isDeviceMotionAvailable else { status = .unavailable; return }
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .denied, .restricted:
            status = .notAuthorized
            return
        default: break
        }
        manager.delegate = self
        isRunning = true
        status = .waiting
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error = error as NSError?, error.domain == CMErrorDomain,
               error.code == Int(CMErrorMotionActivityNotAuthorized.rawValue) {
                self.status = .notAuthorized
                return
            }
            guard let m = motion else { return }
            if self.status != .connected { self.status = .connected }
            self.onSample?(MotionSample(
                time: m.timestamp,
                pitch: m.attitude.pitch, roll: m.attitude.roll, yaw: m.attitude.yaw,
                pitchRate: m.rotationRate.x, rollRate: m.rotationRate.y, yawRate: m.rotationRate.z))
        }
    }

    /// Stops the motion stream (saves battery on the AirPods and the Mac while paused).
    func stop() {
        guard isRunning else { return }
        manager.stopDeviceMotionUpdates()
        isRunning = false
        status = .paused
    }

    // While stopped (paused), keep showing "Paused" rather than connection changes.
    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        if isRunning { status = .connected }
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        if isRunning { status = .disconnected }
    }
}
