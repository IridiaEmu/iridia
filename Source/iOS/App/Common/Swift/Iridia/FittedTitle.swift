// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI
import UIKit

extension View {
  /// A navigation title that never ends in "…": the large title when it fits the width at the current text size,
  /// otherwise the small title, which may take two lines.
  @ViewBuilder
  func fittedNavigationTitle(_ title: String, large: Bool = true) -> some View {
    #if os(iOS)
    modifier(FittedNavigationTitle(title: title, prefersLarge: large))
    #else
    navigationTitle(title)
    #endif
  }
}

#if os(iOS)
private struct FittedNavigationTitle: ViewModifier {
  let title: String
  let prefersLarge: Bool
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var width: CGFloat = 0

  func body(content: Content) -> some View {
    let large = prefersLarge && fitsLarge
    content
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(large ? .large : .inline)
      .toolbar {
        if !large {
          ToolbarItem(placement: .principal) {
            Text(title)
              .font(.headline)
              .multilineTextAlignment(.center)
              .lineLimit(2)
              .minimumScaleFactor(0.75)
              .accessibilityAddTraits(.isHeader)
          }
        }
      }
  }

  private var fitsLarge: Bool {
    guard width > 0 else { return true }
    let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
    let base = UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: traits)
    let font = UIFont(descriptor: base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor, size: base.pointSize)
    return (title as NSString).size(withAttributes: [.font: font]).width <= width - 40
  }
}
#endif
