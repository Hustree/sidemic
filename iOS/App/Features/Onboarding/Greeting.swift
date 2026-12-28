enum Greeting {
    /// Nil without a name: there is no one to greet.
    static func text(name: String?, hour: Int) -> String? {
        guard let name else { return nil }
        let part = switch hour {
        case 5..<12: "morning"
        case 12..<18: "afternoon"
        default: "evening"
        }
        return "Good \(part), \(name)."
    }
}
