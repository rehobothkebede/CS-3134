import Foundation
import CoreLocation
import Combine

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isRequesting = false
    @Published private(set) var errorMessage: String?

    private let manager = CLLocationManager()
    private var onLocation: ((CLLocation) -> Void)?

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
            manager.requestLocation()
        case .denied, .restricted:
            errorMessage = "Allow location in Settings to take a photo with GPS."
            cancelRequest()
        @unknown default:
            errorMessage = "Location is unavailable. Please try again."
            cancelRequest()
        }
    }

    func cancelRequest() {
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
        guard let location = locations.last else {
            errorMessage = "No location was found. Please try again."
            cancelRequest()
            return
        }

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
        cancelRequest()
        errorMessage = "Could not get photo location: \(error.localizedDescription)"
    }
}
