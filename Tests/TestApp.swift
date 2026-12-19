#if TEST_APP
import SwiftUI

@main
struct TestApp: App {
    @State private var status = "Checking offline audio…"
    var body: some Scene {
        Window("Dodori Tests", id: "results") {
            Text(status).padding(30).frame(width: 490, height: 180)
                .textSelection(.enabled).task {
                    Tests.progress = { status = $0 }
                    status = await Tests.run()
                }
        }
    }
}
#endif
