//
//  Nemotron_3_5_TestApp.swift
//  Nemotron-3.5-Test
//
//  Created by Benjamin Lee on 5/30/26.
//

import SwiftUI
import SwiftData

@main
struct Nemotron_3_5_TestApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
