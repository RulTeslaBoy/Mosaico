import SwiftUI
import SwiftData

@main struct MosaicoApp: App {
    private let result: Result<ModelContainer, Error>
    init() { result = Result { try WorkspaceStore.make() } }
    var body: some Scene {
        WindowGroup {
            switch result {
            case .success(let container):
                LibraryView().modelContainer(container).tint(Design.accent)
            case .failure(let error):
                ContentUnavailableView("No se pudo abrir la biblioteca",
                    systemImage: "externaldrive.badge.exclamationmark",
                    description: Text(error.localizedDescription))
            }
        }
    }
}
