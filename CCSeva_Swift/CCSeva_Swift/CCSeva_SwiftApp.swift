//
//  CCSeva_SwiftApp.swift
//  CCSeva_Swift
//
//  Created by 道长 on 2025/11/10.
//

import SwiftUI
import CoreData

@main
struct CCSeva_SwiftApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
