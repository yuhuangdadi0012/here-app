@preconcurrency import CoreLocation
import Foundation

@MainActor
final class LocationManager: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var location: CLLocation?
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var locationName = "手动浏览模式"
    @Published private(set) var locationErrorMessage: String?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private let arguments = ProcessInfo.processInfo.arguments

    override init() {
        if arguments.contains("-HereMockLocationDenied") {
            authorizationStatus = .denied
        } else if arguments.contains("-HereMockLocationAllowed") {
            authorizationStatus = .authorizedWhenInUse
        } else {
            authorizationStatus = manager.authorizationStatus
        }
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestLocation() {
        if arguments.contains("-HereMockLocationDenied") {
            location = nil
            locationName = "手动浏览模式"
            locationErrorMessage = "定位权限未开启。你可以手动搜索地点继续浏览，发布时也可以选择模糊位置保护隐私。"
            return
        }
        if arguments.contains("-HereMockLocationAllowed") {
            let mocked = CLLocation(latitude: 31.2304, longitude: 121.4737)
            location = mocked
            locationName = "上海市"
            locationErrorMessage = nil
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            locationErrorMessage = nil
            manager.requestLocation()
        default:
            locationErrorMessage = "定位未开启。你仍然可以搜索城市、学校、商场或景点浏览公开内容；Here 不会默认公开你的精准位置。"
            break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            locationErrorMessage = nil
            manager.requestLocation()
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            locationErrorMessage = "定位权限未开启。你可以手动搜索地点继续浏览，发布时也可以选择模糊位置保护隐私。"
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        location = latest
        locationErrorMessage = nil
        updateLocationName(for: latest)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationErrorMessage = "暂时无法获取当前位置。你可以手动搜索地点继续浏览。"
    }

    private func updateLocationName(for location: CLLocation) {
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            Task { @MainActor in
                guard let self else { return }
                let placemark = placemarks?.first
                let name = placemark?.name ?? placemark?.locality ?? placemark?.administrativeArea
                self.locationName = name?.isEmpty == false ? name! : "当前位置"
            }
        }
    }
}
