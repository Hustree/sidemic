import XCTest

/// Reads the app's own sources. Runs on the simulator, which can see the Mac's files.
final class SourceRuleTests: XCTestCase {
    private static let colourLiteral =
        #"\bColor\(|UIColor|#colorLiteral|Color\.[a-z]|\.(red|blue|green|orange|yellow|purple|pink|teal|mint|cyan|indigo|brown|gray|black|white|primary|secondary)\b"#

    private func sources() throws -> [(path: String, text: String)] {
        let app = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("App")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        return try files.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !$0.path.contains("/Debug/") }
            .map { ($0.path, try String(contentsOf: $0, encoding: .utf8)) }
    }

    func testFeatureCodeUsesColourTokensOnly() throws {
        let files = try sources().filter { !$0.path.contains("/DesignSystem/") }
        XCTAssertGreaterThan(files.count, 10)
        for file in files {
            for (index, line) in file.text.components(separatedBy: "\n").enumerated() {
                XCTAssertNil(line.range(of: Self.colourLiteral, options: .regularExpression),
                             "Literal colour at \(file.path):\(index + 1): \(line)")
            }
        }
    }

    func testTheColourRuleCatchesLiterals() {
        for bad in ["Color(red: 1, green: 0, blue: 0)", ".foregroundStyle(.secondary)", "fill(Color.red)"] {
            XCTAssertNotNil(bad.range(of: Self.colourLiteral, options: .regularExpression), bad)
        }
        for good in ["theme.secondaryText", "ColorPicker(\"Custom\", selection: custom)", "theme.accent"] {
            XCTAssertNil(good.range(of: Self.colourLiteral, options: .regularExpression), good)
        }
    }

    func testTheAppNameIsNotTypedIntoText() throws {
        for file in try sources() {
            XCTAssertNil(file.text.range(of: #""[^"\n]*(SideMic|SideMic)[^"\n]*""#, options: .regularExpression), file.path)
        }
    }
}
