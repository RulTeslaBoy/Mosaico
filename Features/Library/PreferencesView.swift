import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct PreferencesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("language") private var language = "es"
    @AppStorage("appearance") private var appearance = "system"
    @State private var pick = false
    @State private var syncing = false
    @State private var status = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Idioma")) {
                    Picker(tr("Idioma"), selection: $language) {
                        Text(verbatim: "Español").tag("es")
                        Text(verbatim: "English").tag("en")
                        Text(verbatim: "简体中文").tag("zh-Hans")
                    }.pickerStyle(.segmented)
                }
                Section(tr("Apariencia")) {
                    Picker(tr("Tema"), selection: $appearance) {
                        Text(tr("Sistema")).tag("system")
                        Text(tr("Claro")).tag("light")
                        Text(tr("Oscuro")).tag("dark")
                    }.pickerStyle(.segmented)
                }
                Section {
                    Text(tr("Elige la misma carpeta privada de iCloud Drive en ambos dispositivos. Sincroniza primero aquí y luego en el otro dispositivo."))
                    Button(tr("Sincronizar proyectos"), systemImage: "icloud.and.arrow.up") { pick = true }
                    if syncing { ProgressView() }
                    if !status.isEmpty { Text(status).font(.callout) }
                } header: { Text("iCloud Drive") } footer: {
                    Text(tr("Incluye todos los proyectos y sus archivos. Los documentos sin proyecto y las eliminaciones de documentos no se transfieren."))
                }
            }.disabled(syncing)
            .navigationTitle(tr("Configuración")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(tr("Listo")) { dismiss() }.disabled(syncing) }
        }
        .interactiveDismissDisabled(syncing)
        .environment(\.locale, Locale(identifier: language))
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        .fileImporter(isPresented: $pick, allowedContentTypes: [.folder]) { result in
            do {
                let folder = try result.get()
                syncing = true
                status = ""
                Task { @MainActor in
                    defer { syncing = false }
                    do {
                        try await ProjectSync.run(context, directory: folder)
                        status = tr("Sincronización local completada. Espera a que iCloud termine de subir los archivos.")
                    } catch { status = error.localizedDescription }
                }
            } catch { status = error.localizedDescription }
        }
    }
}
