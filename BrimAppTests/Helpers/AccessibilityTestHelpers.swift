import ApplicationServices
import Cocoa
import XCTest

/// An element as VoiceOver meets it, read through the accessibility API.
struct SpokenElement: Sendable {
    let role: String
    /// What VoiceOver reads as its name: its description, else its title, else its text.
    let name: String
    /// Text VoiceOver reads after the name when it differs from it, as a text's own text beside its label.
    let value: String
    /// What VoiceOver reads after a pause, or on asking.
    let help: String
    let children: [SpokenElement]

    /// This element and every one below it, in the order VoiceOver reaches them.
    var all: [SpokenElement] { [self] + children.flatMap(\.all) }
}

/// The elements VoiceOver reaches in `view`, hosted in a window ordered in but unseen.
@MainActor
func spokenElements(
    in view: NSView, size: NSSize = NSSize(width: 1040, height: 900), file: StaticString = #filePath, line: UInt = #line
) async -> [SpokenElement] {
    let title = UUID().uuidString
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
    window.title = title
    window.isReleasedWhenClosed = false
    window.contentView = view
    // The accessibility API reaches only windows that are ordered in, so this one is, unseen and letting clicks through.
    window.alphaValue = 0
    window.ignoresMouseEvents = true
    window.animationBehavior = .none
    window.orderFront(nil)
    defer { window.close() }
    // The app answers its own accessibility requests on the thread that asks, and its views are main-thread only.
    let app = AXUIElementCreateApplication(getpid())
    let windows = attribute(kAXWindowsAttribute, of: app) as? [AXUIElement] ?? []
    guard let shown = windows.first(where: { attribute(kAXTitleAttribute, of: $0) as? String == title }) else {
        XCTFail(
            "The accessibility API doesn't list the window, of \(windows.count) it lists, as when the display is asleep", file: file,
            line: line)
        return []
    }
    return element(shown).children.filter { $0.name != title }
}

private func element(_ element: AXUIElement) -> SpokenElement {
    let name =
        [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute]
        .compactMap { attribute($0, of: element) as? String }.first { !$0.isEmpty } ?? ""
    let value = attribute(kAXValueAttribute, of: element) as? String ?? ""
    let children = attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
    return SpokenElement(
        role: attribute(kAXRoleAttribute, of: element) as? String ?? "", name: name, value: value,
        help: attribute(kAXHelpAttribute, of: element) as? String ?? "",
        children: children.map(BrimAppTests.element))
}

private func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}
