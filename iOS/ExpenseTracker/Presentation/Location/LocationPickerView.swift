import SwiftUI
import MapKit

/// Search for a place, tap the map to drop a pin, or use the current location.
@MainActor
struct LocationPickerView: View {
    @State private var viewModel: LocationPickerViewModel
    @Environment(\.dismiss) private var dismiss
    let onSelect: (ExpenseLocation) -> Void

    init(initial: ExpenseLocation?, onSelect: @escaping (ExpenseLocation) -> Void) {
        _viewModel = State(initialValue: LocationPickerViewModel(initial: initial))
        self.onSelect = onSelect
    }

    var body: some View {
        @Bindable var vm = viewModel

        NavigationStack {
            Group {
                if vm.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    mapView
                } else {
                    suggestionList
                }
            }
            .navigationTitle("Location")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $vm.query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search places or addresses")
            .onChange(of: vm.query) { vm.queryChanged() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await vm.useCurrentLocation() } } label: {
                        Label("Current location", systemImage: "location.fill")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { confirmBar }
            .overlay { if vm.isResolving { ProgressView().padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
            .alert("Location", isPresented: Binding(get: { vm.errorMessage != nil },
                                                    set: { if !$0 { vm.errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(vm.errorMessage ?? "")
            }
        }
    }

    private var mapView: some View {
        @Bindable var vm = viewModel

        return MapReader { proxy in
            Map(position: $vm.cameraPosition) {
                if let selected = vm.selected {
                    Marker(selected.name, coordinate: selected.coordinate)
                }
            }
            .onTapGesture { point in
                if let coordinate = proxy.convert(point, from: .local) {
                    Task { await vm.dropPin(at: coordinate) }
                }
            }
            .overlay(alignment: .top) {
                Text("Tap the map to drop a pin")
                    .font(.footnote)
                    .padding(8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.top, 8)
                    .allowsHitTesting(false)
            }
        }
    }

    private var suggestionList: some View {
        List(viewModel.suggestions) { suggestion in
            Button {
                Task { await viewModel.choose(suggestion) }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.title).foregroundStyle(.primary)
                    if !suggestion.subtitle.isEmpty {
                        Text(suggestion.subtitle).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder
    private var confirmBar: some View {
        if let selected = viewModel.selected {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selected.name).font(.headline).lineLimit(1)
                    if let address = selected.address {
                        Text(address).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer()
                Button("Use") {
                    onSelect(selected)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(.regularMaterial)
        }
    }
}
