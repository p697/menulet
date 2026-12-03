import Foundation
import Testing
@testable import Screens

struct MixingPlaybackTests {
    private let origin = Date(timeIntervalSince1970: 1_000)

    @Test func pauseFreezesTheExactPositionAcrossTimeInTheBackground() {
        var playback = MixingPlayback(position: 0, bounds: 0...12)
        playback.play(at: origin)
        #expect(playback.time(at: origin.addingTimeInterval(2.75)) == 2.75)
        playback.pause(at: origin.addingTimeInterval(2.75))
        #expect(playback.started == nil && playback.position == 2.75)
        #expect(playback.time(at: origin.addingTimeInterval(300)) == 2.75)
        playback.play(at: origin.addingTimeInterval(300))
        #expect(playback.time(at: origin.addingTimeInterval(301.5)) == 4.25)
    }

    @Test func seekingWhilePlayingRebasesElapsedTimeInsteadOfAddingTheOldElapsedTimeAgain() {
        var playback = MixingPlayback(position: 0, bounds: 0...12)
        playback.play(at: origin)
        playback.seek(6, at: origin.addingTimeInterval(4))
        #expect(playback.time(at: origin.addingTimeInterval(4)) == 6)
        #expect(playback.time(at: origin.addingTimeInterval(5)) == 7)
        playback.seek(1, at: origin.addingTimeInterval(5))
        #expect(playback.time(at: origin.addingTimeInterval(5.5)) == 1.5)
        playback.pause(at: origin.addingTimeInterval(5.5))
        playback.seek(8, at: origin.addingTimeInterval(6))
        #expect(playback.started == nil)
        #expect(playback.time(at: origin.addingTimeInterval(30)) == 8)
    }

    @Test func aFinishedExcerptReplaysFromItsOwnBeginningWithoutSpillingIntoOtherSteps() {
        var playback = MixingPlayback(position: 0, bounds: 3...5)
        #expect(playback.position == 3)
        playback.play(at: origin)
        #expect(playback.time(at: origin.addingTimeInterval(100)) == 5)
        playback.pause(at: origin.addingTimeInterval(100))
        #expect(playback.position == 5 && playback.started == nil)
        playback.play(at: origin.addingTimeInterval(101))
        #expect(playback.position == 3)
        #expect(playback.time(at: origin.addingTimeInterval(101.5)) == 3.5)
        playback.seek(-10, at: origin.addingTimeInterval(102))
        #expect(playback.time(at: origin.addingTimeInterval(102)) == 3)
        playback.seek(99, at: origin.addingTimeInterval(103))
        #expect(playback.time(at: origin.addingTimeInterval(103)) == 5)
    }

    @Test func anEarlierClockCannotMakeAPlayingFilmRunBackward() {
        var playback = MixingPlayback(position: 4, bounds: 0...12)
        playback.play(at: origin)
        #expect(playback.time(at: origin.addingTimeInterval(-60)) == 4)
    }
}
