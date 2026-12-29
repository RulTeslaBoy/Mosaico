import Foundation

enum AppLanguage {
    static let tables: [String: Bundle] = {
        var result: [String: Bundle] = [:]
        for code in ["en", "zh-Hans"] {
            if let url = Bundle.main.url(forResource: code, withExtension: "lproj") {
                result[code] = Bundle(url: url)
            }
        }
        return result
    }()
}

func tr(_ source: String) -> String {
    let code = UserDefaults.standard.string(forKey: "language") ?? "es"
    return AppLanguage.tables[code]?.localizedString(forKey: source, value: source, table: "Localizable") ?? source
}

func quantity(_ count: Int, _ singular: String, _ plural: String) -> String {
    "\(count) " + tr(count == 1 ? singular : plural)
}
