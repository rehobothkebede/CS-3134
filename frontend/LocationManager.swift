import Foundation
import CoreLocation
import Combine

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isRequesting = false
    @Published private(set) var errorMessage: String?

    private let manager = CLLocationManager()
    private var onLocation: ((CLLocation) -> Void)?
    private var timeout: Timer?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    // Called only by Take Photo. Fetch one location, then hand it to the camera.
    func requestForPhoto(onLocation: @escaping (CLLocation) -> Void) {
        guard !isRequesting else { return }
        self.onLocation = onLocation
        errorMessage = nil
        isRequesting = true
        requestWhenAuthorized()
    }

    private func requestWhenAuthorized() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            // GPS can work without Wi-Fi; allow time for a fresh outdoor fix.
            if timeout == nil {
                timeout = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
                    self?.errorMessage = "A precise GPS location was not found. Move outdoors and try again."
                    self?.cancelRequest()
                }
            }
            manager.startUpdatingLocation()
        case .denied, .restricted:
            errorMessage = "Allow location in Settings to take a photo with GPS."
            cancelRequest()
        @unknown default:
            errorMessage = "Location is unavailable. Please try again."
            cancelRequest()
        }
    }

    func cancelRequest() {
        timeout?.invalidate()
        timeout = nil
        manager.stopUpdatingLocation()
        onLocation = nil
        isRequesting = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard isRequesting else { return }
        requestWhenAuthorized()
    }

    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard isRequesting else { return }
        guard let location = locations.last(where: {
            $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 50 &&
            abs($0.timestamp.timeIntervalSinceNow) < 15 &&
            CLLocationCoordinate2DIsValid($0.coordinate)
        }) else { return } // Continue waiting rather than attaching a stale/coarse fix.

        // The camera checks freshness and accuracy before embedding GPS tags.
        let completion = onLocation
        cancelRequest()
        completion?(location)
    }

    func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        guard isRequesting else { return }
        if (error as? CLError)?.code == .locationUnknown { return }
        cancelRequest()
        errorMessage = "Could not get photo location: \(error.localizedDescription)"
    }
}
