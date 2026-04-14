//
//  CloseCallApp.swift
//  Close Call
//
//  Created by Salman Navroz on 11/3/25.
//

import SwiftUI

@main
struct CloseCallApp: App {
    @State var callCoordinator = CallCoordinator()

    var body: some Scene {
        WindowGroup {
            Group {
                switch callCoordinator.callState {
                case .idle:
                    ContactsView()
                case .started(let callRole, _):
                    CallView(with: callRole)
                }
            }
            .environment(callCoordinator)
        }
    }
}
