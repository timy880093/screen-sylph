import Testing

@MainActor
struct AppStateTests {
    @Test func selectionResultsMustBelongToCurrentOperation() {
        let fixture = TestSettings()
        let state = AppState(settings: fixture.store)
        let old = state.beginSelection(for: "display")
        let current = state.beginSelection(for: "display")
        #expect(!state.acceptSelection(path: "/stale.mp4", for: "display", token: old))
        #expect(state.previewRevisions["display"] == nil)
        state.finishSelection(for: "display", token: old)
        #expect(state.pending["display"] == current)
        #expect(state.acceptSelection(path: "/new.mp4", for: "display", token: current))
        #expect(!state.acceptSelection(path: "/new.mp4", for: "display", token: old))
        #expect(state.previewRevisions["display"] == current)
        state.finishSelection(for: "display", token: current)
        #expect(state.paths["display"] == "/new.mp4")
        #expect(state.previewRevisions["display"] == current)
        #expect(state.pending["display"] == nil)
    }

    @Test func invalidationRejectsLateResultAndPreservesPreviousSelection() {
        let fixture = TestSettings()
        fixture.store.save(paths: ["display": "/existing.mp4"], fits: [:])
        let state = AppState(settings: fixture.store)
        let token = state.beginSelection(for: "display")
        state.invalidateSelection(for: "display")
        #expect(!state.acceptSelection(path: "/late.mp4", for: "display", token: token))
        state.finishSelection(for: "display", token: token)
        #expect(state.paths["display"] == "/existing.mp4")
        #expect(state.previewRevisions["display"] == nil)
        #expect(state.pending.isEmpty)
    }

    @Test(arguments: [false, true], [false, true])
    func playbackRequiresNeitherPauseNorSleep(paused: Bool, sleeping: Bool) {
        let fixture = TestSettings()
        let state = AppState(settings: fixture.store)
        state.paused = paused
        state.sleeping = sleeping
        #expect(state.shouldPlay == (!paused && !sleeping))
        let restored = AppState(settings: fixture.store)
        #expect(!restored.paused && !restored.sleeping)
    }

    @Test func displaysHaveIndependentOperations() {
        let fixture = TestSettings()
        let state = AppState(settings: fixture.store)
        let first = state.beginSelection(for: "first")
        let second = state.beginSelection(for: "second")
        state.invalidateSelection(for: "first")
        #expect(!state.acceptSelection(path: "/first.mp4", for: "first", token: first))
        #expect(state.acceptSelection(path: "/second.mp4", for: "second", token: second))
        #expect(state.previewRevisions["first"] == nil)
        #expect(state.previewRevisions["second"] == second)
    }
}
