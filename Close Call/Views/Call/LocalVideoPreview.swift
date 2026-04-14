//
//  LocalVideoPreview.swift
//  Close Call
//
//  Created by Salman Navroz on 12/28/25.
//

import SwiftUI

struct LocalVideoPreview: View {
    enum LocalVideoAlignment {
        case topLeading
        case topTrailing
        case bottomLeading
        case bottomTrailing

        var isTrailing: Bool {
            self == .topTrailing || self == .bottomTrailing
        }

        var isTop: Bool {
            self == .topLeading || self == .topTrailing
        }
    }

    let viewModel: LocalVideoViewModel
    let iconsShowing: Bool
    let containerSize: CGSize

    @State private var offset: CGSize = .zero
    @State private var alignment: LocalVideoAlignment = .bottomLeading

    private var scaleAnchor: UnitPoint {
        switch alignment {
        case .topLeading: return .topLeading
        case .topTrailing: return .topTrailing
        case .bottomLeading: return .bottomLeading
        case .bottomTrailing: return .bottomTrailing
        }
    }

    private var padding: EdgeInsets {
        let iconPadding: CGFloat = iconsShowing ? 50 : 25

        switch alignment {
        case .topLeading:
            return EdgeInsets(top: 50, leading: 25, bottom: 0, trailing: 0)
        case .topTrailing:
            return EdgeInsets(top: 50, leading: 0, bottom: 0, trailing: 25)
        case .bottomLeading:
            return EdgeInsets(top: 0, leading: iconPadding, bottom: 25, trailing: 0)
        case .bottomTrailing:
            return EdgeInsets(top: 0, leading: 0, bottom: 25, trailing: iconPadding)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !alignment.isTop { Spacer() }
            HStack {
                if alignment.isTrailing { Spacer() }
                localVideoView()
                    .padding(padding)
                    .offset(offset)
                    .gesture(dragGesture)
                if !alignment.isTrailing { Spacer() }
            }
            if alignment.isTop { Spacer() }
        }
    }

    @ViewBuilder
    func localVideoView() -> some View {
        let frameWidth = containerSize.width * 0.3
        let frameHeight = containerSize.height * 0.3

        ZStack(alignment: .top) {
            if let captureSession = viewModel.captureSession {
                LocalCameraRepresentable(captureSession: captureSession)
                    .clipShape(.rect(cornerRadius: 10))
                    .glassEffect(in: .rect(cornerRadius: 10))
                    .opacity(viewModel.cameraOff ? 0 : 1)
            }

            if viewModel.cameraOff {
                cameraOffView(width: frameWidth, height: frameHeight)
            }
        }
        .frame(width: frameWidth, height: frameHeight, alignment: .top)
        .scaleEffect(iconsShowing ? 1.0 : 0.667, anchor: scaleAnchor)
        .animation(.default, value: iconsShowing)
    }

    @ViewBuilder
    private func cameraOffView(width: CGFloat, height: CGFloat) -> some View {
        Image(systemName: "video.slash.fill")
            .font(.system(size: 22))
            .foregroundStyle(.white)
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: 10))
            .glassEffect(.clear.tint(Color(white: 0.3)), in: .rect(cornerRadius: 10))
            .contentShape(.rect(cornerRadius: 10))
            .transition(.opacity)
    }

    // MARK: - DragGesture logic

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { offset = $0.translation }
            .onEnded { gesture in
                withAnimation(.smooth) {
                    snapToNearestCorner(
                        padding: iconsShowing ? 50 : 25,
                        predictedOffset: gesture.predictedEndTranslation
                    )
                    offset = .zero
                }
            }
    }

    private func snapToNearestCorner(
        padding: CGFloat,
        predictedOffset: CGSize
    ) {
        let scale: CGFloat = iconsShowing ? 1.0 : 0.667
        let frameWidth = containerSize.width * 0.3 * scale
        let frameHeight = containerSize.height * 0.3 * scale

        var centerX: CGFloat
        var centerY: CGFloat

        switch alignment {
        case .topLeading:
            centerX = padding + frameWidth / 2
            centerY = padding + frameHeight / 2
        case .topTrailing:
            centerX = containerSize.width - padding - frameWidth / 2
            centerY = padding + frameHeight / 2
        case .bottomLeading:
            centerX = padding + frameWidth / 2
            centerY = containerSize.height - padding - frameHeight / 2
        case .bottomTrailing:
            centerX = containerSize.width - padding - frameWidth / 2
            centerY = containerSize.height - padding - frameHeight / 2
        }

        centerX += predictedOffset.width
        centerY += predictedOffset.height

        let isTrailing = centerX > containerSize.width / 2
        let isTop = centerY < containerSize.height / 2

        alignment = if isTrailing && isTop {
            .topTrailing
        } else if isTrailing && !isTop {
            .bottomTrailing
        } else if !isTrailing && isTop {
            .topLeading
        } else {
            .bottomLeading
        }
    }
}
