# CS-3134
## Simple Path Project

### Simple Setup (Mac Only)

You need **Xcode**, an **iPhone with iOS 17 or later**, an **Apple Account**, and a **USB-C data cable** (USB-C to Lightning for older iPhones). Stay online during setup.

1. Install and open **Xcode** on your Mac. Let it finish installing the iOS components.
2. Download this project from GitHub using **Code > Download ZIP**, then unzip it. Keep the entire project folder together.
3. Open **`frontend/SimplePath.xcodeproj`**. Wait for Xcode to download MapLibre.
4. Connect your unlocked iPhone to your Mac using the USB-C cable. Tap **Trust** on the phone if asked.
5. In **Xcode > Settings > Apple Accounts** (or **Accounts**), sign in. Then select the **SimplePath** project → **SimplePath** target → **Signing & Capabilities**. Turn on **Automatically manage signing** and choose your **Team**.
6. On your iPhone, turn on **Settings > Privacy & Security > Developer Mode**. Restart and confirm when asked. If the setting is missing, let Xcode finish pairing first.
7. At the top of Xcode, select **SimplePath** and your **iPhone** as the run destination. Press **Command-R** to install and launch the app.
8. Allow **Camera** and **Location While Using the App**, including **Precise Location**.

On campus, open **Camera**, tap **Take Photo**, then open **Map** and choose a destination. After setup and verification, you can unplug the phone and use the bundled campus map and routes without Wi-Fi or cellular data. Keep Location Services enabled. No Python setup or server is needed to use the app.

### Quick Troubleshooting

- **Untrusted Developer:** On the iPhone, go to **Settings > General > VPN & Device Management**. If your developer account appears, select it and tap **Trust** or **Verify App**. Stay online for verification.
- **Signing error:** Check your Team in **Signing & Capabilities**. If the bundle identifier is taken, change it to something unique, such as `com.yourname.simplepath`.
- **Phone missing in Xcode:** Unlock it, reconnect it, and try another data-capable cable. Check **Window > Devices and Simulators**. If its iOS version is unsupported, update Xcode.
- **MapLibre download fails:** Connect to the internet, then choose **File > Packages > Resolve Package Versions** in Xcode.
- **Camera or GPS unavailable:** Check the app's permissions in iPhone Settings. For GPS, move outdoors and try again near a campus walking path.
- **App stops opening later:** Reconnect the phone and press **Command-R** in Xcode to renew the development installation.

More help: [Apple's device setup guide](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) and [Developer Mode instructions](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).

### Camera Functionality & Metadata Parsing
- [ ] Implement camera functionality using AVFoundation.
- [ ] Parse image metadata using ImageIO.
- [ ] Extract latitude and longitude.
- [ ] Use CoreLocation as a fallback.

**Documentation:**
- [AVFoundation](https://developer.apple.com/documentation/avfoundation)
- [ImageIO](https://developer.apple.com/documentation/imageio)
- [GPS Metadata](https://developer.apple.com/documentation/imageio/kcgimagepropertygpsdictionary)
- [CoreLocation](https://developer.apple.com/documentation/corelocation)

### Walking Network & Offline Maps
- [ ] Download Virginia Tech's walking path data.
- [ ] Store geographic data locally.
- [ ] Create a local dataset of campus buildings and destinations.
- [ ] Render the offline map and walking routes.
- [ ] Periodically update geographic data.

**Documentation:**
- [OpenStreetMap - Virginia Tech](https://www.openstreetmap.org/#map=16/37.2296/-80.4220)
- [OSMnx](https://osmnx.readthedocs.io/)
- [MapLibre Native](https://maplibre.org/maplibre-native/)
- [GeoJSON](https://geojson.org/)
- [OpenStreetMap Licensing](https://www.openstreetmap.org/copyright)

### Frontend
- [ ] Create SwiftUI application.
- [ ] Implement camera interface.
- [ ] Create destination input field.
- [ ] Display map and calculated walking route.
- [ ] Display walking distance and estimated time.

**Documentation:**
- [SwiftUI](https://developer.apple.com/documentation/swiftui)
- [MapLibre iOS](https://maplibre.org/maplibre-native/ios/latest/documentation/maplibre/)

### Shortest Path Algorithm
- [x] Read and analyze research paper.
- [ ] Construct weighted graph using campus walking paths.
- [ ] Match geographic coordinates to graph nodes.
- [ ] Implement shortest-path algorithms in Python.
- [ ] Analyze time and space complexity.
- [ ] Compare algorithm performance.
- [ ] Integrate Python into Swift.
- [ ] Test offline routing.

### Abstracts
- [] Rehoboth's Abstract
- [] Shreyas's Abstract