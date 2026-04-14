//
//  UIDeviceOrientation.swift
//  Close Call
//
//  Created by Salman Navroz on 4/11/26.
//

import UIKit

extension UIDeviceOrientation {
    var rotationAngle: CGFloat {
        switch self {
        case .portrait:
            return .pi / 2
        case .landscapeLeft:
            return 0
        case .landscapeRight:
            return .pi
        case .portraitUpsideDown:
            return -.pi / 2
        case .faceUp, .faceDown, .unknown:
            return 0
        @unknown default:
            return 0
        }
    }
}
