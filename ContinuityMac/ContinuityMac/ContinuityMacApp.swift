//
//  ContinuityMacApp.swift
//  ContinuityMac
//
//  Created by Vignesh Chowdary on 13/06/26.
//

import SwiftUI

@main
struct ContinuityMacApp: App {
    private let isRunningTests: Bool
    
    init() {
        let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
        self.isRunningTests = isTesting
        if !isTesting {
            AppDIContainer.registerDependencies()
        }
    }
    
    var body: some Scene {
        WindowGroup {
            if isRunningTests {
                EmptyView()
            } else {
                ContentView()
            }
        }
    }
}

