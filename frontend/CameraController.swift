import AVFoundation
import Combine
import CoreLocation
import Foundation

// Session operations run on one background queue; UI changes run on the main queue.
final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate,
    @unchecked Sendable {
    let session = AVCaptureSession()
    @Published private(set) var isReady = false
    @Published private(set) var isCapturing = false
    @Published private(set) var permissionDenied = false
    @Published private(set) var message = "Allow camera access to take a photo."
    @Published private(set) var photoData: Data?
    @Published private(set) var location: GPSMetadata?

    private let sessionQueue = DispatchQueue(label: "simplepath.camera")
    private let output = AVCapturePhotoOutput()
    private var configured = false
    private var wantsToRun = false
    private var captureInProgress = false

    func start() {
        sessionQueue.async {
            self.wantsToRun = true
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                self.configureAndStart()
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    self.sessionQueue.async {
                        guard self.wantsToRun else { return }
                        if granted { self.configureAndStart() }
                        else { self.showPermissionError() }
                    }
                }
            default:
                self.showPermissionError()
            }
        }
    }

    func stop() {
        sessionQueue.async {
            self.wantsToRun = false
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isReady = false }
        }
    }

    private func showPermissionError() {
        DispatchQueue.main.async {
            self.isReady = false
            self.permissionDenied = true
            self.message = "Camera access is unavailable. Check camera permission in Settings."
        }
    }

    private func configureAndStart() {
        guard wantsToRun else { return }
        if !configured {
            guard let device = AVCaptureDevice.default(
                .builtInWideAngleCamera, for: .video, position: .back
            ) else {
                showError("No rear camera is available. Try this app on an iPhone.")
                return
            }
            do {
                let input = try AVCaptureDeviceInput(device: device)
                session.beginConfiguration()
                session.sessionPreset = .photo
                guard session.canAddInput(input) else {
                    session.commitConfiguration()
                    showError("Could not connect to the camera.")
                    return
                }
                session.addInput(input)
                guard session.canAddOutput(output) else {
                    session.removeInput(input)
                    session.commitConfiguration()
                    showError("Photo capture is unavailable.")
                    return
                }
                session.addOutput(output)
                session.commitConfiguration()
                configured = true
            } catch {
                showError("Could not start the camera: \(error.localizedDescription)")
                return
            }
        }
        if !session.isRunning { session.startRunning() }
        let running = session.isRunning
        DispatchQueue.main.async {
            self.permissionDenied = false
            self.isReady = running
            if self.photoData == nil {
                self.message = running ? "Ready to take a photo." : "Camera could not start."
            }
        }
    }

    func capture(location: CLLocation) {
        sessionQueue.async {
            guard !self.captureInProgress else { return }
            guard self.session.isRunning else {
                self.showError("Camera is not ready. Please tap Take Photo again.")
                return
            }
            guard location.horizontalAccuracy >= 0,
                  location.horizontalAccuracy <= 50,
                  abs(location.timestamp.timeIntervalSinceNow) < 30,
                  CLLocationCoordinate2DIsValid(location.coordinate) else {
                self.showError("A recent location is needed. Please tap Take Photo again.")
                return
            }
            self.captureInProgress = true
            DispatchQueue.main.async {
                self.isCapturing = true
                self.photoData = nil
                self.location = nil
                self.message = "Taking photo..."
            }
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            // Write GPS into the JPEG itself so the extractor can read it later.
            settings.metadata = GPSMetadata(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            ).imageMetadata
            // The starter app supports portrait orientation.
            if let connection = self.output.connection(with: .video),
               connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            showError("Capture failed: \(error.localizedDescription)")
            return
        }
        guard let data = photo.fileDataRepresentation() else {
            showError("Could not read the captured photo.")
            return
        }
        // Keep the original file bytes so any embedded metadata reaches the extractor.
        let coordinates = extractGPSMetadata(imageData: data)
        DispatchQueue.main.async {
            self.photoData = data
            self.location = coordinates
            self.message = coordinates == nil
                ? "Photo captured. No GPS metadata found."
                : "Photo captured with GPS coordinates."
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        sessionQueue.async { self.captureInProgress = false }
        DispatchQueue.main.async { self.isCapturing = false }
        if let error { showError("Capture failed: \(error.localizedDescription)") }
    }

    private func showError(_ text: String) {
        DispatchQueue.main.async { self.message = text }
    }
}
