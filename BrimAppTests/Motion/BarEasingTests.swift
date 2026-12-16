@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct BarEasingTests {
    @Test("A row's bar grows from its old fill to its new one with data timing") func rowBar() async {
        let sut = ContextBarView(fill: 0.6, color: .systemBlue, key: "bar")

        sut.ease(EasedValue(from: 0.2, to: 0.6), from: sut, with: MotionPlayer(reduceMotion: { false }))

        #expect(sut.drawnFill == 0.2)
        #expect(sut.elementValue == 0.6)
        #expect(await eventually { sut.drawnFill == 0.6 })
    }

    @Test("With Reduce Motion a bar takes its new fill at once") func reduceMotion() {
        let sut = ContextBarView(fill: 0.6, color: .systemBlue, key: "bar")

        sut.ease(EasedValue(from: 0.2, to: 0.6), from: sut, with: MotionPlayer(reduceMotion: { true }))

        #expect(sut.drawnFill == 0.6)
    }

    @Test("The focus's bar eases its whole fill, its parts in proportion") func segmentedBar() async throws {
        let sut = SegmentedContextBarView(bar(.parts([part(.instructions, 0.1), part(.latestResponse, 0.3)])))
        #expect(sut.elementValue == 0.4)

        sut.ease(EasedValue(from: 0.2, to: 0.4), from: sut, with: MotionPlayer(reduceMotion: { false }))

        #expect(sut.drawnScale == 0.5)
        #expect(await eventually { sut.drawnScale == 1 })
    }

    @Test("A bar of stripes isn't the same element as a filled one, so it fades in in its place") func stripesKey() {
        let filled = SegmentedContextBarView(bar(.single(0.9)))
        let striped = SegmentedContextBarView(bar(.stripes))

        #expect(filled.elementKey != striped.elementKey)
        #expect(striped.elementValue == nil)
        #expect(StripedBarView(height: 6, cornerRadius: 3, key: "row stripes").elementKey == "row stripes")
        #expect(StripedBarView(height: 6, cornerRadius: 3).elementKey == nil)
    }

    @Test("A session row's bar, filled or striped, is known by its session") func rowKeys() {
        let rows = (PopoverSamples.overview().groups + PopoverSamples.overview(sessions: 2).groups).flatMap(\.apps).flatMap(\.sessions)
        #expect(rows.contains { if case .fill = $0.bar { true } else { false } })
        #expect(rows.contains { $0.bar == .stripes })

        for row in rows {
            let view = SessionListRowView(row)
            let barKeys = descendants(of: view).filter { $0 is ContextBarView || $0 is StripedBarView }.compactMap { ($0 as? any ShownElement)?.elementKey }
            #expect(barKeys.count == 1)
            #expect(barKeys.allSatisfy { $0.hasSuffix("\(row.key)") && $0 != view.elementKey })
        }
    }

    private func bar(_ fill: SegmentedContextBarViewModel.Fill) -> SegmentedContextBarViewModel {
        SegmentedContextBarViewModel(fill: fill, level: .ok, markers: [], accessibilityLabel: "")
    }

    private func part(_ part: SessionInsights.Part, _ fraction: Double) -> SegmentedContextBarViewModel.Part {
        SegmentedContextBarViewModel.Part(part: part, fraction: fraction)
    }
}
