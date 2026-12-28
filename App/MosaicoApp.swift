import SwiftUI
import SwiftData

@main struct MosaicoApp: App {
    private let result: Result<ModelContainer, Error>
    init() {
        #if DEBUG
        let temporary = ProcessInfo.processInfo.environment["MOSAICO_UI_TEST"] == "1"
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
                    #if DEBUG
                    .preferredColorScheme(testAppearance)
                    #endif
            case .failure(let error):
                ContentUnavailableView("No se pudo abrir la biblioteca",
                    systemImage: "externaldrive.badge.exclamationmark",
                    description: Text(error.localizedDescription))
            }
        }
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
