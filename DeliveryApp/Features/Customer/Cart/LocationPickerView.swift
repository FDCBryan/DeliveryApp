import CoreLocation
import MapKit
import SwiftUI

/// Full-screen map for pinning the delivery spot: the customer moves the map under a fixed
/// pin, then confirms. Starts on the last pinned spot, else the phone's location, else the store.
struct LocationPickerView: View {
    let store: Store
    let initial: Coordinate?
    let onConfirm: (Coordinate) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var position: MapCameraPosition
    @State private var center: CLLocationCoordinate2D?
    @State private var locationManager = CLLocationManager()

    init(store: Store, initial: Coordinate?, onConfirm: @escaping (Coordinate) -> Void) {
        self.store = store
        self.initial = initial
        self.onConfirm = onConfirm
        let span = MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        if let initial {
            _position = State(initialValue: .region(MKCoordinateRegion(center: initial.clLocation, span: span)))
        } else {
            let fallback = store.address.coordinate.map {
                MapCameraPosition.region(MKCoordinateRegion(center: $0.clLocation, span: span))
            } ?? .automatic
            _position = State(initialValue: .userLocation(fallback: fallback))
        }
    }

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                UserAnnotation()
                if let storeLocation = store.address.coordinate {
                    Marker(store.name, systemImage: "storefront.fill", coordinate: storeLocation.clLocation)
                        .tint(Brand.red)
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .onMapCameraChange(frequency: .continuous) { context in
                center = context.region.center
            }
            .overlay { centerPin }
            .safeAreaInset(edge: .bottom) { confirmBar }
            .navigationTitle("Delivery location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                // Only asks the first time; afterwards iOS remembers the answer. If the customer
                // declines, the map starts at the store and they move it by hand.
                if locationManager.authorizationStatus == .notDetermined {
                    locationManager.requestWhenInUseAuthorization()
                }
            }
        }
    }

    /// Fixed in the middle of the map; the map moves underneath it.
    private var centerPin: some View {
        Image(systemName: "mappin")
            .font(.system(size: 40, weight: .bold))
            .foregroundStyle(Brand.red)
            .shadow(radius: 2, y: 1)
            .offset(y: -20) // the pin's point, not its middle, marks the spot
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var confirmBar: some View {
        VStack(spacing: 8) {
            Button {
                if locationManager.authorizationStatus == .notDetermined {
                    locationManager.requestWhenInUseAuthorization()
                }
                withAnimation { position = .userLocation(fallback: position) }
            } label: {
                Label("Use my current location", systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.red)
            }
            .buttonStyle(.plain)
            Text("Move the map so the pin is on your door")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button {
                guard let center else { return }
                onConfirm(Coordinate(latitude: center.latitude, longitude: center.longitude))
                dismiss()
            } label: {
                Text("Deliver here")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Brand.red.opacity(center == nil ? 0.4 : 1), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(center == nil)
        }
        .padding()
        .background(.bar)
    }
}

extension Coordinate {
    var clLocation: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
