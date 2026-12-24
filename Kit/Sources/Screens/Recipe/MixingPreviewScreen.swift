import AVFAudio
import Catalog
import Combine
import Foundation
import Ink
import SwiftUI

/// A one-glass preview, deliberately separate from the real preparation clock.
public struct MixingPreviewScreen: View {
    let plan: MixingPlan
    let initialTime: Double?
    let close: () -> Void
    let follow: (() -> Void)?
    @State private var finished = false
    @State private var replayRequest = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction

    public init(plan: MixingPlan, initialTime: Double? = nil, close: @escaping () -> Void, follow: (() -> Void)? = nil)
    {
        self.plan = plan
        self.initialTime = initialTime
        self.close = close
        self.follow = follow
    }

    public var body: some View {
        GeometryReader { viewport in
            InkScroll {
                VStack(spacing: 4) {
                    MixingFilm(
                        plan: plan, initialTime: initialTime,
                        fold: PaperFold(in: viewport, leaving: 240, direction: direction),
                        availableHeight: viewport.size.height - 16,
                        replayRequest: replayRequest, completionChanged: { finished = $0 })
                }
                .padding(.bottom, 16)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity, minHeight: viewport.size.height, alignment: .top)
            }
        }
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomActions }
        .navigationTitle(plan.name)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .inkToolbar {
            ToolbarItem(placement: .primaryAction) { MixingSoundToggle() }
            ToolbarItem(placement: .principal) {
                Text(verbatim: plan.name)
                    .font(InkFont.item(24))
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("mixing.title")
            }
        }
        .sheetCloseButton(close, identifier: "mixing.close")
        .presentationSizing(.page)
    }

    private var bottomActions: some View {
        VStack(spacing: 8) {
            if !reduceMotion {
                // Reserve the replay slot while playing so completion never moves the film or slider.
                ZStack {
                    replayButton.hidden().accessibilityHidden(true)
                    if finished {
                        replayButton.accessibilityIdentifier("mixing.replay")
                    }
                }
            }
            if let follow {
                Button(action: follow) {
                    Label(L10n.tr("跟着调"), systemImage: "arrow.forward")
                        .labelStyle(InkLabelStyle(iconTrailing: true))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.ink)
                .accessibilityIdentifier(finished ? "mixing.finished-follow" : "mixing.follow")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background { PaperFade(edge: .bottom, length: 12) }
    }

    private var replayButton: some View {
        Button { replayRequest += 1 } label: {
            Label(L10n.tr("再看一遍"), systemImage: "arrow.counterclockwise")
                .labelStyle(InkLabelStyle())
        }
        .buttonStyle(.inkQuiet)
    }
}

/// Wall time is consulted only while playing. A pause commits the exact position before backgrounding.
struct MixingPlayback: Equatable {
    var position: Double
    var started: Date?
    let bounds: ClosedRange<Double>

    init(position: Double, bounds: ClosedRange<Double>) {
        self.bounds = bounds
        self.position = min(max(position, bounds.lowerBound), bounds.upperBound)
    }

    func time(at now: Date) -> Double {
        min(
            max(position + (started.map { max(now.timeIntervalSince($0), 0) } ?? 0), bounds.lowerBound),
            bounds.upperBound)
    }

    mutating func play(at now: Date) {
        if position >= bounds.upperBound - 0.001 { position = bounds.lowerBound }
        started = now
    }

    mutating func pause(at now: Date) {
        position = time(at: now)
        started = nil
    }
    mutating func seek(_ value: Double, at now: Date) {
        position = min(max(value, bounds.lowerBound), bounds.upperBound)
        if started != nil { started = now }
    }
}

/// The same finite film drives the full preview and the relevant excerpt in a preparation step.
struct MixingFilm: View {
    let plan: MixingPlan
    let compact: Bool
    let fold: PaperFold
    let availableHeight: CGFloat?
    let active: Bool
    let replayRequest: Int?
    let completionChanged: ((Bool) -> Void)?
    private let captions: MixingCaptions
    @Environment(\.atelierFilm) private var makeFilm
    @State private var film: AtelierFilm?
    @State private var unavailable = false
    @State private var playback: MixingPlayback
    @State private var audio = MixingSoundPlayer()
    @State private var scrubbing = false
    @AppStorage(MixingSoundPlayer.preferenceKey, store: L10n.defaults) private var soundEnabled = true
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    init(
        plan: MixingPlan, interval: ClosedRange<Double>? = nil, compact: Bool = false,
        active: Bool = true, initialTime: Double? = nil, fold: PaperFold = PaperFold(), availableHeight: CGFloat? = nil,
        replayRequest: Int? = nil, completionChanged: ((Bool) -> Void)? = nil
    ) {
        self.plan = plan
        self.compact = compact
        self.fold = fold
        self.availableHeight = availableHeight
        self.active = active
        self.replayRequest = replayRequest
        self.completionChanged = completionChanged
        self.captions = MixingCaptions(plan.storyboard)
        let bounds = interval ?? 0...plan.storyboard.duration
        _playback = State(initialValue: MixingPlayback(position: initialTime ?? bounds.lowerBound, bounds: bounds))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: playback.started == nil || isStatic || !active)) {
            timeline in
            let time = playback.time(at: timeline.date)
            let layout =
                compact
                ? AnyLayout(VStackLayout(spacing: 0))
                : AnyLayout(
                    MixingFilmLayout(
                        allowsColumns: !typeSize.isAccessibilitySize,
                        sceneAspectRatio: 0.75,
                        availableHeight: availableHeight, fold: fold))
            layout {
                Group {
                    if let film {
                        film.frame(time)
                    } else if unavailable || isStatic {
                        Image(systemName: "cube.transparent").accessibilityHidden(true)
                    } else {
                        ProgressView()
                    }
                }
                // In the tablet guide, let the scene take the space left by
                // its controls. Phones retain their fixed-height strip.
                .frame(minHeight: compact ? 225 : nil, idealHeight: compact ? 225 : nil,
                       maxHeight: compact ? min(408, max(225, availableHeight ?? 225)) : nil)
                .frame(maxWidth: .infinity)
                if compact {
                    compactControls(time: time)
                } else {
                    MixingCaption(captions: captions, time: time,
                                  animate: playback.started != nil && !reduceMotion && !scrubbing)
                        .padding(.horizontal, 20)
                        .accessibilityValue(String(plan.storyboard.frame(at: time).beat))
                    stages(time: time)
                        .padding(.horizontal, 20)
                    HStack(spacing: 12) {
                        if !reduceMotion {
                            if replayRequest != nil && time >= playback.bounds.upperBound {
                                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                            } else {
                                playbackButton(time: time, iconOnly: true)
                            }
                        }
                        progress(time: time)
                    }
                    .padding(.horizontal, 20)
                }
            }
            .onChange(of: time, initial: true) { _, value in syncAudio(at: value) }
            .onChange(of: time >= playback.bounds.upperBound, initial: true) { _, finished in
                completionChanged?(finished)
                if finished, playback.started != nil { playback.pause(at: timeline.date) }
            }
        }
        .task(id: active) {
            guard active, !isStatic else { return }
            film = makeFilm?(plan.storyboard)
            unavailable = film == nil
            guard !reduceMotion else {
                playback.seek(playback.bounds.upperBound, at: .now)
                return
            }
            let initialPlayback = playback
            await audio.prepare(plan.storyboard)
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            // Loading Foley must not undo a play/pause/seek made during preparation.
            guard scenePhase == .active, playback == initialPlayback else { return }
            playback.play(at: .now)
        }
        .onChange(of: replayRequest) { _, _ in
            guard replayRequest != nil, active, !reduceMotion, !isStatic else { return }
            playback.seek(playback.bounds.lowerBound, at: .now)
            playback.play(at: .now)
        }
        .onChange(of: playback) { _, _ in syncAudio() }
        .onChange(of: soundEnabled) { _, _ in syncAudio() }
        .onChange(of: active) { _, value in if !value { pause() } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { pause() } }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                pause()
                playback.seek(playback.bounds.upperBound, at: .now)
            }
        }
        .onDisappear { pause() }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in pause() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in pause() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { notification in
            if let value = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
               AVAudioSession.RouteChangeReason(rawValue: value) == .oldDeviceUnavailable { pause() }
        }
        #endif
    }

    private func pause() {
        playback.pause(at: .now)
        audio.stop()
    }

    private func syncAudio(at time: Double? = nil) {
        audio.update(time: time ?? playback.time(at: .now),
                     playing: playback.started != nil && active && soundEnabled && !scrubbing
                        && !reduceMotion && !isStatic && scenePhase == .active)
    }

    private func progress(time: Double) -> some View {
        VStack(spacing: 3) {
            if isStatic {
                // ImageRenderer cannot rasterize the native slider. Keep gallery frames faithful to its scale.
                GeometryReader { geometry in
                    let fraction =
                        (time - playback.bounds.lowerBound) / (playback.bounds.upperBound - playback.bounds.lowerBound)
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.inkFaint).frame(height: 3)
                        Capsule().fill(theme.accent).frame(width: geometry.size.width * fraction, height: 3)
                        Circle().fill(theme.paper).overlay(Circle().stroke(theme.inkFaint, lineWidth: 1))
                            .frame(width: 24, height: 24).offset(x: (geometry.size.width - 24) * fraction)
                    }.frame(height: 32)
                }.frame(height: 32)
            } else {
                Slider(value: Binding(get: { time }, set: { playback.seek($0, at: .now) }), in: playback.bounds,
                       onEditingChanged: { editing in scrubbing = editing; syncAudio() })
                    .tint(theme.accent)
                    .accessibilityLabel(L10n.tr("演示进度"))
                    .accessibilityIdentifier("mixing.progress")
            }
            HStack {
                Text(
                    verbatim:
                        "\(time >= playback.bounds.upperBound ? Int(plan.storyboard.duration.rounded(.up)) : Int(time)) / \(Int(plan.storyboard.duration.rounded(.up)))"
                )
                .font(InkFont.caption(13)).monospacedDigit()
                Spacer()
                Text(L10n.tr("动作示意"))
                    .font(InkFont.caption(13))
            }
            .foregroundStyle(theme.inkSoft)
        }
    }

    private func stages(time: Double) -> some View {
        let selected = plan.storyboard.stage(at: time)
        return HStack(alignment: .top, spacing: 10) {
            ForEach(plan.storyboard.stages, id: \.id) { stage in
                Button {
                    // A chapter is a location in the same film, not a separate player or a new playback session.
                    playback.seek(reduceMotion ? max(stage.start, stage.end - 0.001) : stage.start, at: .now)
                } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        HandRule(
                            seed: UInt64(910 + stage.id), color: selected == stage.id ? theme.accent : theme.inkFaint
                        )
                        .frame(height: 2)
                        Text(verbatim: stage.title).font(InkFont.caption(14))
                            .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(selected == stage.id ? theme.accent : theme.inkSoft)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(stage.title)
                .accessibilityAddTraits(selected == stage.id ? [.isSelected] : [])
                .accessibilityIdentifier("mixing.stage.\(stage.id)")
            }
        }
    }

    private func playbackButton(time: Double, iconOnly: Bool) -> some View {
        let title =
            playback.started != nil
            ? L10n.tr("暂停") : (time >= playback.bounds.upperBound ? L10n.tr("再看一遍") : L10n.tr("播放"))
        let symbol =
            playback.started != nil
            ? "pause.fill" : (time >= playback.bounds.upperBound ? "arrow.counterclockwise" : "play.fill")
        return Button {
            if playback.started != nil { playback.pause(at: .now) } else { playback.play(at: .now) }
        } label: {
            if iconOnly {
                Image(systemName: symbol).frame(width: 20, height: 28)
            } else {
                Label(title, systemImage: symbol)
            }
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(playback.started != nil ? "mixing.pause" : "mixing.play")
        .font(InkFont.body(compact ? 14 : 17))
        .foregroundStyle(theme.ink)
        .buttonStyle(.inkQuiet)
    }

    private func compactControls(time: Double) -> some View {
        HStack(spacing: 24) {
            if reduceMotion {
                Button {
                    skip(from: time, direction: -1)
                } label: {
                    Image(systemName: "backward.end")
                }
                .accessibilityLabel(L10n.tr("上一个动作"))
                .accessibilityIdentifier("mixing.previous")
                Text(L10n.tr("逐步看动作")).font(InkFont.caption(14))
                Button {
                    skip(from: time, direction: 1)
                } label: {
                    Image(systemName: "forward.end")
                }
                .accessibilityLabel(L10n.tr("下一个动作"))
                .accessibilityIdentifier("mixing.next")
            } else {
                playbackButton(time: time, iconOnly: false)
                MixingSoundToggle()
            }
        }
        .foregroundStyle(theme.ink)
        .buttonStyle(.inkQuiet)
        .frame(maxWidth: .infinity)
        .controlSize(.regular)
    }

    private func skip(from time: Double, direction: Int) {
        let storyboard = plan.storyboard
        let current = storyboard.frame(at: time).beat
        let target = min(max(current + direction, 0), storyboard.beats.count - 1)
        // Reduced motion uses each action's settled keyframe, never a continuously moving loop.
        let end = storyboard.start(of: target) + storyboard.beats[target].duration
        playback.pause(at: .now)
        playback.seek(reduceMotion ? end - 0.001 : storyboard.start(of: target), at: .now)
    }
}

private struct MixingSoundToggle: View {
    @AppStorage(MixingSoundPlayer.preferenceKey, store: L10n.defaults) private var enabled = true
    var body: some View {
        Button { enabled.toggle() } label: {
            Image(systemName: enabled ? "speaker.wave.2" : "speaker.slash")
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.inkQuiet)
        .accessibilityLabel(enabled ? L10n.tr("关闭音效") : L10n.tr("开启音效"))
        .accessibilityIdentifier("mixing.sound")
        .accessibilityAddTraits(enabled ? [.isSelected] : [])
    }
}
