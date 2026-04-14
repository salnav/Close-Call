//
//  RemoteVideoView.swift
//  Close Call
//
//  Created by Salman Navroz on 12/28/25.
//

import SwiftUI

struct RemoteVideoView: View {
    let viewModel: RemoteVideoViewModel
    let size: CGSize

    var body: some View {
        Group {
            let peerName = viewModel.peerName ?? "Unknown User"
                ZStack {
                    remoteVideoView()
                        .opacity(viewModel.callStarted ? 1 : 0)
                    if !viewModel.callStarted {
                        placeholderView(text: viewModel.isCaller ? "Calling \(peerName)..." : "Connecting...")
                    } else if viewModel.peerCameraOff {
                        placeholderView(text: peerName)
                    }
                }
                .animation(.easeIn, value: viewModel.callStarted)

        }
        .zIndex(0)
        .transition(.opacity)
        .animation(.default, value: viewModel.callStarted)
    }

    @ViewBuilder
    func remoteVideoView() -> some View {
        RemoteVideoRepresentable(viewModel: viewModel)
            .frame(width: size.width, height: size.height)
            .clipped()
    }

    @ViewBuilder
    private func placeholderView(text: String) -> some View {
        ZStack {
            Color(white: 0.1)
                .ignoresSafeArea()
            Text(text)
                .font(.largeTitle)
                .fontWeight(.semibold)
                .fontDesign(.default)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(.horizontal, 50)
                .offset(y: -50)
        }

    }
}
