import Testing
@testable import MacPortsUICore

@Suite struct UpdateStatusTests {

    @Test func updateStatusFreshTree() {
        let s = UpdateStatus.evaluate(daysSinceSelfupdate: 5)
        #expect(s.needsSelfupdate == false)
        #expect(s.title.contains("up to date"))
    }

    @Test func updateStatusStaleTree() {
        let s = UpdateStatus.evaluate(daysSinceSelfupdate: 45)
        #expect(s.needsSelfupdate == true)
        #expect(s.title.contains("days old"))
    }

    @Test func updateStatusUnknownTree() {
        let s = UpdateStatus.evaluate(daysSinceSelfupdate: nil)
        #expect(s.needsSelfupdate == true)
        #expect(s.detail.contains("unknown"))
    }
}
