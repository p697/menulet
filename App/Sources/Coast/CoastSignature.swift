import Catalog
import Engine
import Ink
import SwiftUI

/// An arrival, not an infinite emitter. All drawing is finished in under two seconds.
struct CoastSignature: View {
    let game: CoastSession
    let small: Bool
    @State private var signed = false

    var body: some View {
        Button { game.present(.guests) } label: {
            VStack(spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: "laurel.leading")
                    Text(CoastOrder.tr(game.postcard == nil ? "杯垫册" : "酒馆来信"))
                        .font(InkFont.headline(small ? 15 : 20))
                    Text(game.postcard == nil ? "12 / 12" : "6 / 6").font(InkFont.english(19))
                    Image(systemName: "laurel.trailing")
                }
                .foregroundStyle(BarInk.forest)
                HStack(spacing: -3) {
                    ForEach(CoastOrder.guests.indices, id: \.self) { i in
                        CoastArt("guest\(i)").scaledToFit()
                            .frame(width: small ? 37 : 50, height: small ? 37 : 50)
                            .rotationEffect(.degrees(Double(i) * 2.7 - 7))
                            .offset(y: signed ? 0 : 9)
                            .opacity(signed ? 1 : 0)
                            .animation(game.reduced ? nil : .spring(duration: 0.39).delay(0.12 * Double(i)), value: signed)
                    }
                }
            }
            .padding(.vertical, 9).padding(.horizontal, 17)
            .background(BarInk.ivory.opacity(0.94), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 18).inset(by: 3).stroke(BarInk.brass.opacity(0.66), lineWidth: 0.8))
            .shadow(color: BarInk.brown.opacity(0.17), radius: 6, y: 2)
        }
        .accessibilityIdentifier("bar.completedSet")
        .onAppear { signed = true }
    }
}

/// A brief sweep around a successful seal. Confined to the awarded coaster.
struct CoastStampFlash: View {
    @State private var revealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion {
            ZStack {
                Circle().stroke(BarInk.gilt, lineWidth: revealed ? 0.3 : 1.6)
                    .scaleEffect(revealed ? 1.56 : 0.72)
                ForEach(0..<13, id: \.self) { i in
                    Capsule().fill(i % 3 == 1 ? BarInk.gilt : BarInk.brass)
                        .frame(width: 1.5, height: i % 2 == 0 ? 7 : 4)
                        .offset(y: revealed ? -46 : -18)
                        .rotationEffect(.degrees(Double(i) * 360 / 13))
                }
            }
            .opacity(revealed ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeOut(duration: 0.79).delay(0.31)) { revealed = true }
            }
        }
    }
}
