// The counter: an iOS app of one screen, which reads its price from the
// server at `-server <url>` and counts mugs.
import SwiftUI

@main
struct Counter: App {
  var body: some Scene { WindowGroup { Home() } }
}

struct Home: View {
  @State private var price: String?
  @State private var count = 0

  var body: some View {
    VStack(spacing: 24) {
      Text("Counter").font(.largeTitle).accessibilityIdentifier("title")
      Text(price.map { "A mug is \($0)" } ?? "Loading").accessibilityIdentifier("price")
      Text("\(count)").accessibilityIdentifier("count")
      Button("Add") { count += 1 }.accessibilityIdentifier("add")
      Button("Empty the cart") { count = 0 }
    }
    .task {
      guard let server = UserDefaults.standard.string(forKey: "server"),
        let url = URL(string: server + "/price"),
        let (data, _) = try? await URLSession.shared.data(from: url)
      else { return }
      price = String(decoding: data, as: UTF8.self)
    }
  }
}
