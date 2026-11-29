import Testing
@testable import MacPortsUICore

@Suite struct OutdatedDetailStateTests {

    @MainActor
    @Test func loadOutdatedPreservesDetailStateByName() {
        let s = MacPortsService()
        let old = OutdatedPort(name: "curl", installedVersion: "8.22.0_0",
                               availableVersion: "8.23.0_2", summary: "loaded summary")
        s.outdatedPorts = [old]
        s.outdatedDetailState = ["curl": .loaded]

        s.applyOutdatedPorts([
            OutdatedPort(name: "curl", installedVersion: "8.22.0_0", availableVersion: "8.23.0_2")
        ])

        #expect(s.outdatedPorts.first?.summary == "loaded summary")
        #expect(s.outdatedDetailState["curl"] == .loaded)
    }

    @MainActor
    @Test func loadOutdatedDropsStateForMissingPorts() {
        let s = MacPortsService()
        s.outdatedPorts = [OutdatedPort(name: "curl", installedVersion: "1", availableVersion: "2")]
        s.outdatedDetailState = ["curl": .loaded, "git": .failed("old error")]

        s.applyOutdatedPorts([
            OutdatedPort(name: "curl", installedVersion: "1", availableVersion: "3")
        ])

        #expect(s.outdatedDetailState["curl"] == .loaded)
        #expect(s.outdatedDetailState["git"] == nil)
    }
}
