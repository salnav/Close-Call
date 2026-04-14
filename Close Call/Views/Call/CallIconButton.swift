//
//  CallIconButton.swift
//  Close Call
//
//  Created by Salman Navroz on 12/28/25.
//

import SwiftUI

struct CallIconButton: View {
    let color: Color
    let symbol: String
    let name: String
    let action: (() -> Void)?

    var body: some View {
        VStack(spacing: Constants.Call.iconSpacing) {
            Button {
                action?()
            } label: {
                ZStack {
                    iconPlatter(color: color)
                    iconSymbol(symbol: symbol)
                }
            }
            iconText(name: name)
        }
        .geometryGroup()
    }

    private func iconPlatter(color: Color) -> some View {
        Circle()
            .frame(width: Constants.Call.iconSize, height: Constants.Call.iconSize)
            .glassEffect(.clear.tint(color.opacity(Constants.Call.iconOpacity)).interactive(), in: .circle)
            .preferredColorScheme(.light)
            .foregroundStyle(.clear)
    }

    private func iconSymbol(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 25))
            .foregroundColor(.white)
            .contentTransition(.symbolEffect(.replace))
    }

    private func iconText(name: String) -> some View {
        Text(name)
            .foregroundStyle(.white)
            .font(.system(size: 12.5, design: .rounded))
    }
}
