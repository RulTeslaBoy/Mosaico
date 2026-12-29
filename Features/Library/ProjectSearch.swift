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
                Section(tr("Contenido")) {
                    Picker(tr("Tipo"), selection: $filters.scope) {
                        ForEach(ProjectSearch.Scope.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker(tr("Palabras"), selection: $filters.anyWord) {
                        Text(tr("Todas")).tag(false)
                        Text(tr("Cualquiera")).tag(true)
                    }
                    Toggle(tr("Solo títulos"), isOn: $filters.titlesOnly)
                }
                Section(tr("Fecha de modificación")) {
                    Button(tr("Últimos 7 días")) {
                        filters.through = Date()
                        filters.from = Calendar.current.date(byAdding: .day, value: -6, to: Date())
                    }
                    dateField(tr("Desde"), $filters.from)
                    dateField(tr("Hasta"), $filters.through)
                    if invalid { Text(tr("La fecha final debe ser igual o posterior a la inicial.")).foregroundStyle(Design.accent) }
                }
                Button(tr("Restablecer filtros")) { filters = ProjectSearch() }
            }
            .navigationTitle(tr("Búsqueda avanzada")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Listo")) { dismiss() }.disabled(invalid)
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
