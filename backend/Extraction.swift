import Foundation
import ImageIO

// Structure to store extracted GPS coordinates
struct GPSMetadata: Codable {
    let latitude: Double
    let longitude: Double

    var imageMetadata: [String: Any] {
        [kCGImagePropertyGPSDictionary as String: [
            kCGImagePropertyGPSLatitude as String: abs(latitude),
            kCGImagePropertyGPSLatitudeRef as String: latitude < 0 ? "S" : "N",
            kCGImagePropertyGPSLongitude as String: abs(longitude),
            kCGImagePropertyGPSLongitudeRef as String: longitude < 0 ? "W" : "E"
        ]]
    }
}

// Function to extract GPS metadata from an image
func extractGPSMetadata(imageData: Data) -> GPSMetadata? {

    // Create an image source from the image data
    guard let source = CGImageSourceCreateWithData(
        imageData as CFData, nil
    ) else {
        return nil
    }

    // Extract metadata from the image
    guard let metadata = CGImageSourceCopyPropertiesAtIndex(
        source, 0, nil
    ) as? [String: Any] else {
        return nil
    }

    // Extract the GPS dictionary
    guard let gpsData = metadata[
        kCGImagePropertyGPSDictionary as String
    ] as? [String: Any] else {
        return nil
    }

    // Extract latitude, longitude, and compass directions
    guard var latitude = gpsData[
        kCGImagePropertyGPSLatitude as String
    ] as? Double,

    var longitude = gpsData[
        kCGImagePropertyGPSLongitude as String
    ] as? Double,

    let latitudeRef = gpsData[
        kCGImagePropertyGPSLatitudeRef as String
    ] as? String,

    let longitudeRef = gpsData[
        kCGImagePropertyGPSLongitudeRef as String
    ] as? String else {
        return nil
    }

    // Adjust latitude based on direction
    latitude = latitudeRef == "S"
        ? -abs(latitude) : abs(latitude)

    // Adjust longitude based on direction
    longitude = longitudeRef == "W"
        ? -abs(longitude) : abs(longitude)

    // Validate GPS coordinates
    guard (-90...90).contains(latitude),
          (-180...180).contains(longitude) else {
        return nil
    }

    // Return extracted GPS coordinates
    return GPSMetadata(
        latitude: latitude,
        longitude: longitude
    )
}
