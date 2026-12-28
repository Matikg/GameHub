import Router
import SwiftUI

typealias MobileRouter = NavigationRouter<MobileRoute>

enum MobileRoute: Hashable, View {
    case joinGame

    var body: some View {
        switch self {
        case .joinGame:
            ContentView()
        }
    }
}
