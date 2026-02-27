import SwiftUI

/// Root tab view that houses Chat, Peers, and Settings tabs.
struct ContentView: View {
    @StateObject private var viewModel = MeshViewModel()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some View {
        Group {
            if !hasCompletedOnboarding {
                OnboardingView(hasCompletedOnboarding: $hasCompletedOnboarding, viewModel: viewModel)
            } else {
                mainTabView
            }
        }
        .onChange(of: hasCompletedOnboarding) { completed in
            if completed {
                viewModel.startMesh()
            }
        }
        .onAppear {
            if hasCompletedOnboarding {
                viewModel.startMesh()
            }
        }
    }

    private var mainTabView: some View {
        TabView {
            NavigationStack {
                ChatView(viewModel: viewModel)
            }
            .tabItem {
                Label("Chat", systemImage: "bubble.left.and.bubble.right")
            }

            NavigationStack {
                PeersView(viewModel: viewModel)
            }
            .tabItem {
                Label("Peers", systemImage: "person.2")
            }

            NavigationStack {
                SettingsView(viewModel: viewModel)
            }
            .tabItem {
                Label("Settings", systemImage: "gear")
            }
        }
        .overlay(alignment: .top) {
            if !viewModel.isRunning && hasCompletedOnboarding {
                meshControlBanner
            }
        }
    }

    private var meshControlBanner: some View {
        Button {
            viewModel.startMesh()
        } label: {
            HStack {
                Image(systemName: "antenna.radiowaves.left.and.right")
                Text("Tap to start mesh network")
                    .font(.subheadline)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(20)
        }
        .padding(.top, 4)
    }
}
