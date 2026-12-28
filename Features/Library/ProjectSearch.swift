import SwiftUI

struct ProjectSearch {
    enum Scope: String, CaseIterable { case all = "Todo", notes = "Notas", boards = "Lienzos" }
    var scope = Scope.all
    var anyWord = false
    var titlesOnly = false
    var from: Date?
    var through: Date?
    var active: Bool { scope != .all || anyWord || titlesOnly || from != nil || through != nil }

    func includes(_ date: Date, calendar: Calendar = .current) -> Bool {
        if let from, date < calendar.startOfDay(for: from) { return false }
        if let through, calendar.startOfDay(for: date) > calendar.startOfDay(for: through) { return false }
        return true
    }

    func matches(_ words: [String], title: String, body: @autoclosure () -> [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let missing = words.filter { !title.localizedStandardContains($0) }
        if missing.isEmpty || (anyWord && missing.count < words.count) { return true }
        guard !titlesOnly else { return false }
        let fields = body()
        func containsWord(_ word: String) -> Bool { fields.contains { $0.localizedStandardContains(word) } }
        return anyWord ? missing.contains(where: containsWord) : missing.allSatisfy(containsWord)
    }
}

struct SearchOptions: View {
    @Binding var filters: ProjectSearch
    @Environment(\.dismiss) private var dismiss
    private var invalid: Bool {
        guard let from = filters.from, let end = filters.through else { return false }
        return Calendar.current.startOfDay(for: from) > Calendar.current.startOfDay(for: end)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Contenido") {
                    Picker("Tipo", selection: $filters.scope) {
                        ForEach(ProjectSearch.Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker("Palabras", selection: $filters.anyWord) {
                        Text("Todas").tag(false)
                        Text("Cualquiera").tag(true)
                    }
                    Toggle("Solo títulos", isOn: $filters.titlesOnly)
                }
                Section("Fecha de modificación") {
                    Button("Últimos 7 días") {
                        filters.through = Date()
                        filters.from = Calendar.current.date(byAdding: .day, value: -6, to: Date())
                    }
                    dateField("Desde", $filters.from)
                    dateField("Hasta", $filters.through)
                    if invalid { Text("La fecha final debe ser igual o posterior a la inicial.").foregroundStyle(Design.accent) }
                }
                Button("Restablecer filtros") { filters = ProjectSearch() }
            }
            .navigationTitle("Búsqueda avanzada").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }.disabled(invalid)
                }
            }
        }.interactiveDismissDisabled(invalid).tint(Design.accent)
    }

    @ViewBuilder private func dateField(_ title: String, _ date: Binding<Date?>) -> some View {
        Toggle(title, isOn: Binding(get: { date.wrappedValue != nil },
                                     set: { date.wrappedValue = $0 ? Date() : nil }))
        if let value = date.wrappedValue {
            DatePicker(title, selection: Binding(get: { date.wrappedValue ?? value },
                                                 set: { date.wrappedValue = $0 }), displayedComponents: .date)
        }
    }
}
