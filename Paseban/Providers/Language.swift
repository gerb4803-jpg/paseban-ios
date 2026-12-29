import Foundation

enum Language {
    static var code: String {
        let choice = UserDefaults.standard.string(forKey:"language") ?? "system"
        if ["id","jv","en"].contains(choice) { return choice }
        return Bundle.main.preferredLocalizations.first ?? "en"
    }

    static func text(_ key: String.LocalizationValue) -> String {
        let bundle = Bundle.main.path(forResource:code, ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return String(localized:key,bundle:bundle,locale:Locale(identifier:code))
    }
}
