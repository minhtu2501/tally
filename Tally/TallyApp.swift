import SwiftUI

@main
struct TallyApp: App {
    init() {
        // Must run before TallyScenes reads preferences.
        LegacyDefaultsMigration.migrateStandardDefaults()
    }

    var body: some Scene {
        TallyScenes()
    }
}
