// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: what every console shows while a game starts, until its first frame: the game's picture and name,
// and what it's doing ("Loading", or "Preparing shaders" with how far along it is).

#if os(iOS)
import SwiftUI
import UIKit

struct GameLoadingCard: View {
  let title: String
  let artwork: UIImage?
  /// Shown when there's no artwork.
  var symbol = "gamecontroller.fill"
  let status: String
  /// 0...1 while shaders are prepared; nil shows moving dots.
  var progress: Double? = nil
  var note: String? = nil
  var accent: Color = .white
  /// Shown as a Close button when starting takes too long.
  var onClose: (() -> Void)? = nil

  var body: some View {
    VStack(spacing: 14) {
      Group {
        if let artwork {
          Image(uiImage: artwork)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
        } else {
          ZStack {
            Color.white.opacity(0.08)
            Image(systemName: symbol)
              .font(.system(size: 40, weight: .medium))
              .foregroundStyle(.white.opacity(0.75))
          }
        }
      }
      .frame(width: 112, height: 112)
      .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
      .shadow(color: .black.opacity(0.5), radius: 12, y: 6)

      Text(title)
        .font(.system(size: 19, weight: .bold))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .fixedSize(horizontal: false, vertical: true)

      HStack(spacing: 8) {
        if progress == nil { LoadingDots(color: accent) }
        Text(status)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(.white.opacity(0.85))
      }
      if let progress {
        ProgressView(value: min(max(progress, 0), 1))
          .tint(accent)
          .frame(width: 200)
      }
      if let note {
        Text(note)
          .font(.system(size: 12))
          .foregroundStyle(.white.opacity(0.6))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let onClose {
        Button(action: onClose) {
          Text(L("Close"))
            .font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Capsule().fill(.white.opacity(0.16)))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 22)
    .frame(maxWidth: 300)
    .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(white: 0.11).opacity(0.94)))
    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    .allowsHitTesting(onClose != nil)
    .accessibilityElement(children: onClose == nil ? .combine : .contain)
    .accessibilityLabel("\(title), \(status)")
  }
}

/// Shown instead of the loading card when a game can't be started, with a way back to the shelf.
struct GameStartFailedCard: View {
  let title: String
  let message: String
  let onClose: () -> Void

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 30))
        .foregroundStyle(.yellow)
      Text(title)
        .font(.system(size: 18, weight: .bold))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .lineLimit(2)
      Text(message)
        .font(.system(size: 14))
        .foregroundStyle(.white.opacity(0.8))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      Button(action: onClose) {
        Text(L("Close"))
          .font(.system(size: 16, weight: .semibold))
          .frame(maxWidth: .infinity, minHeight: 44)
          .background(Capsule().fill(.white.opacity(0.16)))
          .foregroundStyle(.white)
      }
      .buttonStyle(.plain)
      .padding(.top, 4)
    }
    .padding(22)
    .frame(maxWidth: 320)
    .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(white: 0.11).opacity(0.96)))
    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
  }
}

/// Three dots that brighten in turn.
struct LoadingDots: View {
  var color: Color = .white

  var body: some View {
    TimelineView(.animation(minimumInterval: 0.2)) { context in
      let step = Int(context.date.timeIntervalSinceReferenceDate * 3) % 3
      HStack(spacing: 4) {
        ForEach(0..<3, id: \.self) { i in
          Circle()
            .fill(color.opacity(i == step ? 1 : 0.35))
            .frame(width: 6, height: 6)
        }
      }
    }
    .accessibilityHidden(true)
  }
}
#endif
