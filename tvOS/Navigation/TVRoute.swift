import Router
import SwiftUI

typealias TVRouter = NavigationRouter<TVRoute>

enum TVRoute: Hashable, View {
    case createRoom

    var body: some View {
        switch self {
        case .createRoom:
            ContentView()
        }
    }
}
