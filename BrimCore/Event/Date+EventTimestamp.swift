import Foundation

extension Date {
    var millisecondsSince1970: Double {
        timeIntervalSince1970 * 1_000
    }
}
