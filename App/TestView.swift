import SwiftUI

struct TestView: View {
    @ObservedObject private var log = Log.shared
    @ObservedObject private var health = Health.shared
    @ObservedObject private var place = Place.shared
    @AppStorage("healthAsked") private var healthAsked = false

    private var woken: Int { log.entries.filter(\.background).count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if healthAsked {
                        ForEach(["Steps", "Kilometres", "Active kcal"], id: \.self) { LabeledContent($0, value: health.today[$0] ?? "Nothing yet") }
                    } else {
                        Button("Allow Health") { Task { await health.ask() } }
                    }
                } header: { Text("Health") } footer: { if !healthAsked { Text("Choose Turn On All, then Allow.") } }

                Section {
                    LabeledContent("Permission", value: place.allowed.words)
                    if place.allowed != .authorizedAlways { Button("Allow Location") { place.ask() } }
                    LabeledContent("Town", value: place.city ?? "Nothing yet")
                } header: { Text("Place") } footer: {
                    if place.allowed != .authorizedAlways {
                        Text("Choose Allow While Using App, then Change to Always Allow. If no question appears, use Settings, Apps, 1618, Location.")
                    }
                }

                Section("This copy") {
                    LabeledContent("Works until", value: expires?.formatted(date: .abbreviated, time: .shortened) ?? "Unknown")
                    LabeledContent("Events while off screen", value: "\(woken)")
                }

                Section("What happened") {
                    ForEach(log.entries) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.what)
                            Text(e.at.formatted(date: .abbreviated, time: .standard) + (e.background ? ", in the background" : "") + (e.locked ? ", locked" : ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("1618 test")
            .task { if healthAsked { await health.read() } }
            .refreshable { await health.read() }
        }
        .fontDesign(.serif)
        .preferredColorScheme(.dark)
    }
}
