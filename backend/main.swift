import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else {
    fail("Usage: \(CommandLine.arguments[0]) /path/to/photo.jpg")
}

let imageURL = URL(fileURLWithPath: CommandLine.arguments[1])

do {
    let imageData = try Data(contentsOf: imageURL)
    guard let location = extractGPSMetadata(imageData: imageData) else {
        fail("Could not extract valid GPS metadata. Use an image with saved location data.")
    }
    print("Latitude: \(location.latitude)")
    print("Longitude: \(location.longitude)")
} catch {
    fail("Could not read image: \(error.localizedDescription)")
}
