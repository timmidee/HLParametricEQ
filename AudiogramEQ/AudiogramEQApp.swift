//
//  AudiogramEQApp.swift
//  AudiogramEQ
//
//  Hearing Loss EQ Optimizer for Roon
//

import SwiftUI

@main
struct AudiogramEQApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.automatic)
        .defaultSize(width: 1100, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}
