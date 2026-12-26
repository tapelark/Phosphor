#if DEBUG
import SwiftUI
import UIKit

extension View {
    /// Lays the app out for the other orientation or another window size: the Simulator can
    /// only be turned and resized by hand.
    func screenshotWindow() -> some View { modifier(ScreenshotWindow()) }
}

private struct ScreenshotWindow: ViewModifier {
    private let sizes = ScreenshotMode.windowSizes
    @State private var current = 0

    func body(content: Content) -> some View {
        if !sizes.isEmpty {
            let size = sizes[current % sizes.count]
            GeometryReader { screen in
                // Wider than the screen: on its side, for the picture to be turned back.
                let isTurned = size.width > screen.size.width
                content
                    .safeAreaPadding(.top, 24)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .rotationEffect(.degrees(isTurned ? 90 : 0))
                    .position(x: screen.size.width / 2, y: screen.size.height / 2)
            }
            .ignoresSafeArea()
            .background(.black)
            .statusBarHidden()
            .task {
                while sizes.count > 1, !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(6))
                    current += 1
                }
            }
        } else {
            content.task {
                guard ScreenshotMode.isLandscape else { return }
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                }
            }
        }
    }
}
#endif
