import GuideKit
import MapKit
import SwiftUI

/// The map fills the screen; the tour controls or the story playing now sit at the bottom.
struct RootView: View {
    @Environment(GuideModel.self) private var model
    @Namespace private var mapScope
    @State private var showStops = Screenshots.screen == "stops"
    @State private var showSettings = Screenshots.screen == "settings"
    @State private var showList = Screenshots.screen == "mylist"
    @State private var showAround = Screenshots.screen == "around"

    var body: some View {
        ZStack {
            GuideMapView(scope: mapScope)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomPanel
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .mapScope(mapScope)
        .sheet(isPresented: $showStops) {
            StopsListView()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showList) {
            MyListView()
        }
        .fullScreenCover(isPresented: $showAround) {
            AroundView()
        }
        .sheet(item: selectedStop) { stop in
            StopDetailView(stop: stop)
        }
        .fullScreenCover(isPresented: onboarding) {
            OnboardingView()
        }
    }

    private var selectedStop: Binding<Stop?> {
        Binding(
            get: { model.selectedStopID.flatMap { model.stop(id: $0) } },
            set: { model.selectedStopID = $0?.id }
        )
    }

    private var onboarding: Binding<Bool> {
        Binding(
            get: { !model.hasOnboarded && (Screenshots.screen == nil || Screenshots.screen == "welcome") },
            set: { if !$0 { model.hasOnboarded = true } }
        )
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 10) {
            statusChip
            Spacer()
            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 10) {
                    CircleButton(symbol: "safari.fill", label: "Around Me") { showAround = true }
                    CircleButton(symbol: "star.fill", label: "My List") { showList = true }
                    CircleButton(symbol: "list.bullet", label: "All stops") { showStops = true }
                    CircleButton(symbol: "gearshape.fill", label: "Settings") { showSettings = true }
                }
                // Shows only while the map is turned away from north; tap it to point north again.
                MapCompass(scope: mapScope)
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var statusChip: some View {
        if model.isTouring {
            HStack(spacing: 6) {
                Circle().fill(model.source == .demo ? Color.orange : Color.green).frame(width: 8, height: 8)
                (Text(model.source == .demo ? "Demo drive" : "Listening for stops")
                    + Text(model.lastFix.flatMap { Areas.name(at: $0.point) }.map { " · \($0)" } ?? ""))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
        }
    }

    @ViewBuilder
    private var bottomPanel: some View {
        if model.narrator.current != nil {
            NowPlayingCard()
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            TourPanel()
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct CircleButton: View {
    var symbol: String
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
