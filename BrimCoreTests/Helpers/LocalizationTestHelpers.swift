import XCTest

/// BrimCore's framework bundle, which holds its string catalogs.
func brimCoreBundle(file: StaticString = #filePath, line: UInt = #line) throws -> Bundle {
    try XCTUnwrap(Bundle.allFrameworks.first { $0.bundleIdentifier?.hasSuffix(".BrimCore") == true }, "BrimCore isn't loaded", file: file, line: line)
}

/// Fails for every key that one of the bundle's localisations has in `table` and another lacks, plain or plural.
/// Keys are compared rather than values, since a value in the development language may equal its key.
func assertLocalizedKeysExist(in bundle: Bundle, _ table: String, file: StaticString = #filePath, line: UInt = #line) {
    let localizations = bundle.localizations.filter { $0 != "Base" }.compactMap { localization -> (String, Set<String>)? in
        guard let path = bundle.path(forResource: localization, ofType: "lproj"), let localized = Bundle(path: path) else {
            XCTFail("Couldn't find bundle for localization: \(localization)", file: file, line: line)
            return nil
        }
        let keys = localizedKeys(in: localized, table: table)
        if keys.isEmpty { XCTFail("Couldn't load table '\(table)' for localization: \(localization)", file: file, line: line) }
        return (localization, keys)
    }
    let allKeys = localizations.reduce(Set<String>()) { $0.union($1.1) }

    XCTAssertFalse(localizations.isEmpty, "No localizations in \(bundle.bundleURL.lastPathComponent)", file: file, line: line)
    for (localization, keys) in localizations {
        for key in allKeys.subtracting(keys).sorted() {
            XCTFail("Missing (\(localization)) localized string for key: '\(key)' in table: '\(table)'", file: file, line: line)
        }
    }
}

/// The keys a localisation's compiled table holds: plain strings and plural rules.
private func localizedKeys(in bundle: Bundle, table: String) -> Set<String> {
    let files = ["strings", "stringsdict"].compactMap { bundle.path(forResource: table, ofType: $0) }
    return Set(files.flatMap { (NSDictionary(contentsOfFile: $0)?.allKeys as? [String]) ?? [] })
}
