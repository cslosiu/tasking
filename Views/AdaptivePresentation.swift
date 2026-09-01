import SwiftUI

extension View {
  /// Presents as a sheet on iPhone, and full screen on iPad and other regular-width layouts.
  func adaptiveSheet<Content: View>(
    isPresented: Binding<Bool>,
    @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    modifier(AdaptiveSheetModifier(isPresented: isPresented, sheetContent: content))
  }
}

private struct AdaptiveSheetModifier<SheetContent: View>: ViewModifier {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  @Binding var isPresented: Bool
  @ViewBuilder let sheetContent: () -> SheetContent

  private var useFullScreen: Bool {
    horizontalSizeClass == .regular
  }

  func body(content: Content) -> some View {
    if useFullScreen {
      content
        .fullScreenCover(isPresented: $isPresented, content: sheetContent)
    } else {
      content
        .sheet(isPresented: $isPresented, content: sheetContent)
    }
  }
}
