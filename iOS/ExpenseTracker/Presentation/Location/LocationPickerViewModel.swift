import Foundation
import Observation
import MapKit
import _MapKit_SwiftUI

struct PlaceSuggestion: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let completion: MKLocalSearchCompletion
}

@MainActor
@Observable
final class LocationPickerViewModel {
    var query = ""
    var cameraPosition: MapCameraPosition
    var errorMessage: String?
    private(set) var suggestions: [PlaceSuggestion] = []
    private(set) var selected: ExpenseLocation?
    private(set) var isResolving = false

    private let completer = PlaceSearchCompleter()
    private let currentLocation = CurrentLocationProvider()

    /// Ho Chi Minh City, used until the user picks something.
    private static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 10.7769, longitude: 106.7009),
        span: MKCoordinateSpan(latitudeDelta: 0.15, longitudeDelta: 0.15))

    init(initial: ExpenseLocation?) {
        selected = initial
        if let initial {
            cameraPosition = .region(MKCoordinateRegion(
                center: initial.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
        } else {
            cameraPosition = .region(Self.defaultRegion)
        }
        completer.onResults = { [weak self] results in
            Task { @MainActor in
                self?.suggestions = results.map {
                    PlaceSuggestion(title: $0.title, subtitle: $0.subtitle, completion: $0)
                }
            }
        }
    }

    func queryChanged() {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            suggestions = []
        } else {
            completer.update(query: trimmed)
        }
    }

    /// A suggestion from the search list → resolve it to coordinates.
    func choose(_ suggestion: PlaceSuggestion) async {
        isResolving = true
        defer { isResolving = false }
        do {
            let response = try await MKLocalSearch(request: MKLocalSearch.Request(completion: suggestion.completion)).start()
            guard let item = response.mapItems.first else {
                errorMessage = "Couldn't find that place."
                return
            }
            let coordinate = item.placemark.coordinate
            select(ExpenseLocation(name: item.name ?? suggestion.title,
                                   latitude: coordinate.latitude, longitude: coordinate.longitude,
                                   address: ReverseGeocoder.address(from: item.placemark)),
                   recenter: true)
            query = ""
            suggestions = []
        } catch {
            errorMessage = "Place search failed. Check your connection and try again."
        }
    }

    /// Tap on the map. Works offline (the pin just gets a generic name).
    func dropPin(at coordinate: CLLocationCoordinate2D) async {
        isResolving = true
        defer { isResolving = false }
        let info = await ReverseGeocoder.describe(coordinate)
        select(ExpenseLocation(name: info.name, latitude: coordinate.latitude, longitude: coordinate.longitude,
                               address: info.address),
               recenter: false)
    }

    func useCurrentLocation() async {
        isResolving = true
        defer { isResolving = false }
        do {
            let coordinate = try await currentLocation.requestCoordinate()
            let info = await ReverseGeocoder.describe(coordinate)
            select(ExpenseLocation(name: info.name, latitude: coordinate.latitude, longitude: coordinate.longitude,
                                   address: info.address),
                   recenter: true)
        } catch LocationError.denied {
            errorMessage = "Location access is turned off. Enable it in Settings, or search for a place instead."
        } catch {
            errorMessage = "Couldn't get your current location."
        }
    }

    private func select(_ location: ExpenseLocation, recenter: Bool) {
        selected = location
        if recenter {
            cameraPosition = .region(MKCoordinateRegion(
                center: location.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
        }
    }
}
