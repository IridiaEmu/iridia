// Common/Swift/MenuKit/InfoShelf.swift
// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

/// Fixed-height bar under a tile grid: the focused item's description, and its current value when it
/// has one. Keeps its height when there is nothing to say so the grid never jumps.
struct InfoShelf: View {
  let text: String?
  let value: String?
  /// tvOS: the focused item's name and glyph, shown above the description.
  var title: String? = nil
  var icon: String? = nil
  @Environment(\.iridia) private var theme

  var body: some View {
    #if os(tvOS)
    tvBody
    #else
    touchBody
    #endif
  }

  #if os(tvOS)
  /// tvOS help bar under the pause grid: accent glyph, `body` description, the value as an accent `tag`, on a panel.
  private var tvBody: some View {
    HStack(spacing: IridiaDesign.Spacing.l.rawValue) {
      Image(systemName: icon ?? "info.circle")
        .font(IridiaDesign.symbolFont(.shelf))
        .foregroundStyle(IridiaDesign.color(.accent))
        .frame(width: IridiaDesign.Spacing.xl.rawValue)
      VStack(alignment: .leading, spacing: IridiaDesign.Spacing.xxs.rawValue) {
        if let title {
          Text(title)
            .iridiaText(.nav)
            .foregroundStyle(IridiaDesign.color(.textSecondary))
        }
        Text(text ?? " ")
          .iridiaText(.body)
          .foregroundStyle(IridiaDesign.color(.textPrimary))
          .lineLimit(2)
      }
      Spacer(minLength: 0)
      if let value, !value.isEmpty {
        Text(value)
          .iridiaText(.tag)
          .foregroundStyle(IridiaDesign.color(.accent))
      }
    }
    .padding(.horizontal, IridiaDesign.Spacing.l.rawValue)
    .padding(.vertical, IridiaDesign.Spacing.m.rawValue)
    .frame(maxWidth: .infinity, minHeight: theme.shelfHeight, alignment: .leading)
    .iridiaPanel()
  }
  #endif

  private var touchBody: some View {
    HStack(spacing: 10) {
      Image(systemName: "info.circle")
        .foregroundStyle(.white.opacity(0.7))
      Text(text ?? " ")
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(3)
      Spacer(minLength: 0)
      if let value, !value.isEmpty {
        Text(value)
          .font(.subheadline.weight(.semibold))
          .monospacedDigit()
          .foregroundStyle(.white)
      }
    }
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity, minHeight: theme.shelfHeight, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
        .fill(theme.tileFill)
    )
  }
}
