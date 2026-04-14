//
//  CallState.swift
//  Close Call
//
//  Created by Salman Navroz on 2/11/26.
//

import Foundation

enum CallState {
    case idle
    case started(CallRole, callID: UUID)
}
