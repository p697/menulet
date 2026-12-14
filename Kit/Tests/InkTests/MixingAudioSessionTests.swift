import Testing
@testable import Ink

@MainActor @Suite struct MixingAudioSessionTests {
    private actor AudioLog {
        var changes: [Bool] = []
        func log(_ enabled: Bool) { changes.append(enabled) }
    }

    @Test func quickHandoffsKeepOneRouteUntilTheLastPlayerLeaves() async {
        let log = AudioLog()
        let route = MixingAudioSession.Route { await log.log($0); return true }
        let film = MixingAudioSession(route: route)
        let bar = MixingAudioSession(route: route)
        film.request()
        bar.request()
        film.release()
        film.release()
        #expect(await bar.waitForAudio())
        #expect(!film.ready)
        for _ in 0..<60 { bar.request() }
        #expect(await log.changes == [true])
        bar.release()
        await route.transition?.value
        #expect(await log.changes == [true, false])
        #expect(!route.active)
    }

    @Test func dismissalDuringActivationLeavesNoPlayingSession() async {
        let log = AudioLog()
        let route = MixingAudioSession.Route { await log.log($0); return true }
        let bar = MixingAudioSession(route: route)
        bar.request()
        bar.release()
        await route.transition?.value
        await route.transition?.value
        #expect(await log.changes == [true, false])
        #expect(!route.active && !bar.ready)
    }

    @Test func aFailedRouteCanBeRequestedAgainButNeverRetriesEveryFrame() async {
        let log = AudioLog()
        let route = MixingAudioSession.Route { await log.log($0); return false }
        let bar = MixingAudioSession(route: route)
        bar.request()
        #expect(await !bar.waitForAudio())
        for _ in 0..<60 { bar.request() }
        #expect(await log.changes == [true])
        bar.release()
        bar.request()
        #expect(await !bar.waitForAudio())
        #expect(await log.changes == [true, true])
    }
}
