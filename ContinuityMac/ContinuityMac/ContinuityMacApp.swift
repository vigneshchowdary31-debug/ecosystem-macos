//
//  ContinuityMacApp.swift
//  ContinuityMac
//
//  Created by Vignesh Chowdary on 13/06/26.
//

import SwiftUI

@main
struct ContinuityMacApp: App {
    init() {
        AppDIContainer.registerDependencies()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
