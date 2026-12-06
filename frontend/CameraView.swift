import AVFoundation
import SwiftUI
import UIKit

struct CameraView: View {
    var onPhotoCaptured: (GPSMetadata) -> Void = { _ in }

    @StateObject private var camera = CameraController()
    @StateObject private var locationManager = LocationManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 16) {
            Text("Simple Path").font(.largeTitle.bold())

            CameraPreview(session: camera.session)
                .overlay {
                    if !camera.isReady {
                        Text("Camera preview")
                            .foregroundStyle(.white)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .frame(maxHeight: .infinity)
                .accessibilityLabel("Live camera preview")

            if let data = camera.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 100)
                    .accessibilityLabel("Last captured photo")
            }

            Text(camera.message)
                .font(.callout)
                .multilineTextAlignment(.center)

            if let errorMessage = locationManager.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            if let location = camera.location {
                Text("Latitude: \(location.latitude)\nLongitude: \(location.longitude)")
                    .font(.callout.monospacedDigit())
                    .textSelection(.enabled)
            }

            if camera.permissionDenied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }

            Button {
                locationManager.requestForPhoto { location in
                    camera.capture(location: location)
                }
            } label: {
                Label(locationManager.isRequesting ? "Getting location..." :
                        (camera.isCapturing ? "Capturing..." : "Take Photo"), systemImage: "camera.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!camera.isReady || camera.isCapturing || locationManager.isRequesting)
        }
        .padding()
        .onReceive(camera.$location) { location in
            // Only publish GPS extracted from a successfully processed photo.
            // Starting another capture must not clear the existing map marker.
            if let location { onPhotoCaptured(location) }
        }
        .onAppear { if scenePhase == .active { camera.start() } }
        .onDisappear {
            locationManager.cancelRequest()
            camera.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { camera.start() }
            else { camera.stop() }
            if phase == .background { locationManager.cancelRequest() }
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let connection = previewLayer.connection,
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}
