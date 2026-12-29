import SwiftUI
import SwiftData

@main struct MosaicoApp: App {
    @AppStorage("language") private var language = "es"
    @AppStorage("appearance") private var appearance = "system"
    private let result: Result<ModelContainer, Error>
    init() {
        #if DEBUG
        let temporary = ProcessInfo.processInfo.environment["MOSAICO_UI_TEST"] == "1"
        if temporary {
            UserDefaults.standard.set("es", forKey: "language")
            UserDefaults.standard.set("system", forKey: "appearance")
        }
        result = Result {
            let store = try WorkspaceStore.make(inMemory: temporary)
            if temporary && ProcessInfo.processInfo.environment["MOSAICO_FIXTURE"] == "1" {
                try ReviewFixture.seed(store.mainContext)
            }
            return store
        }
        #else
        result = Result { try WorkspaceStore.make() }
        #endif
    }
    var body: some Scene {
        WindowGroup {
            switch result {
            case .success(let container):
                LibraryView().modelContainer(container).tint(Design.accent)
                    .overlay { LaunchStar() }
                    .environment(\.locale, Locale(identifier: language))
                    .preferredColorScheme(theme)
            case .failure(let error):
                ContentUnavailableView("No se pudo abrir la biblioteca",
                    systemImage: "externaldrive.badge.exclamationmark",
                    description: Text(error.localizedDescription))
            }
        }
    }
    private var theme: ColorScheme? {
        #if DEBUG
        if let testAppearance { return testAppearance }
        #endif
        return appearance == "dark" ? .dark : appearance == "light" ? .light : nil
    }
    #if DEBUG
    private var testAppearance: ColorScheme? {
        switch ProcessInfo.processInfo.environment["MOSAICO_APPEARANCE"] {
        case "Dark": .dark
        case "Light": .light
        default: nil
        }
    }
    #endif
}

private struct LaunchStar: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var expanded = false
    @State private var visible = true
    var body: some View {
        if visible {
            ZStack {
                Design.paper.ignoresSafeArea()
                Image("LaunchStar").resizable().scaledToFit().frame(width: 136, height: 136)
                    .scaleEffect(expanded || reduced ? 1 : 0.72)
                    .rotationEffect(.degrees(expanded || reduced ? 0 : -22.5))
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            .transition(.opacity)
            .task {
                withAnimation(reduced ? nil : .easeOut(duration: 0.36)) { expanded = true }
                try? await Task.sleep(for: .milliseconds(reduced ? 160 : 470))
                withAnimation(.easeOut(duration: 0.18)) { visible = false }
            }
        }
    }
}
