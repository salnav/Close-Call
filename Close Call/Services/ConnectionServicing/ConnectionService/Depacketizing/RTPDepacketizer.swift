//
//  RTPDepacketizer.swift
//  Close Call
//
//  Created by Salman Navroz on 11/27/25.
//

import AVKit
import OSLog
import AsyncQueue

class RTPDepacketizer: Depacketizing {
    // MARK: - Properties

    private let videoFragmentCache = RTPFragmentCache()
    private let videoQueue = AsyncQueue()
    private let audioQueue = AsyncQueue()
    private let heartbeatQueue = AsyncQueue()

    weak var delegate: DepacketizingDelegate?

    // MARK: - Audio Warmup

    private enum AudioPhase {
        case warmingUp(packetsReceived: Int)
        case paused(since: ContinuousClock.Instant)
        case normal
    }

    /// Tuned: enough packets for the audio pipeline to stabilize before pausing to sync
    private let warmupCount = 100
    /// Pause after warmup to let the audio buffer fill and prevent initial playback glitches
    private let pauseDuration: Duration = .seconds(2)
    private var phase: AudioPhase = .warmingUp(packetsReceived: 0)
}

// MARK: - Public API

extension RTPDepacketizer {
    func depacketize(_ packet: Data) {
        guard let header = RTPHeader.decode(from: packet) else {
            Logger.rtp.error("Failed to decode rtp header")
            return
        }

        switch header.payloadType {
        case .video:
            videoQueue.enqueue { [weak self] in
                await self?.processVideoPacket(packet, header: header)
            }
        case .audio:
            audioQueue.enqueue { [weak self] in
                await self?.processAudioPacket(packet, header: header)
            }
        case .heartbeat:
            heartbeatQueue.enqueue { [weak self] in
                await self?.processHeartbeatPacket(packet)
            }
        default:
            break
        }
    }

    func stopDepacketizing() {}
}

// MARK: - Packet Processing

extension RTPDepacketizer {
    private func processAudioPacket(_ packet: Data, header: RTPHeader) async {
        switch phase {
        case .warmingUp(let packetsReceived):
            if packetsReceived == 0 {
                await forwardAudioPacket(packet, header: header)
            }
            guard packetsReceived > warmupCount else {
                phase = .warmingUp(packetsReceived: packetsReceived + 1)
                return
            }
            phase = .paused(since: .now)
        case .paused(let pauseTime):
            guard .now - pauseTime >= pauseDuration else { return }
            audioQueue.flush()
            phase = .normal
        case .normal:
            await forwardAudioPacket(packet, header: header)
        }
    }

    private func processHeartbeatPacket(_ packet: Data) async {
        let payload = extractPayload(from: packet)
        guard let heartbeat = Heartbeat.decode(from: payload) else {
            Logger.rtp.error("Failed to decode heartbeat")
            return
        }
        await delegate?.didReceiveHeartbeat(heartbeat)
    }
}

// MARK: - Forwarding

extension RTPDepacketizer {
    private func forwardAudioPacket(_ packet: Data, header: RTPHeader) async {
        let payload = extractPayload(from: packet)
        let timestamp = convertTimestamp(header.timestamp)

        let audioData = AudioData(
            data: payload,
            timestamp: timestamp
        )
        await delegate?.didDepacketizeAudio(audioData: audioData)
    }

    private func forwardVideoData(
        nalData: Data,
        rtpTimestamp: UInt32,
        sequenceNumber: UInt16,
        orientation: UIDeviceOrientation
    ) async {
        let convertedTimestamp = convertTimestamp(rtpTimestamp)
        let videoData = VideoData(
            nalData: nalData,
            timestamp: convertedTimestamp,
            sequenceNumber: sequenceNumber,
            orientation: orientation
        )
        await delegate?.didDepacketizeVideo(videoData: videoData)
    }
}

// MARK: - Video Packet Routing

extension RTPDepacketizer {
    private enum VideoPayloadType {
        case fuA
        case singleNal
        case unsupported
    }

    private func processVideoPacket(_ packet: Data, header: RTPHeader) async {
        let payload = extractPayload(from: packet)

        let payloadType = getVideoPayloadType(from: payload)
        switch payloadType {
        case .singleNal:
            guard payload.count > 1 else {
                Logger.rtp.error("Video packet too small for orientation byte")
                return
            }
            let orientation = UIDeviceOrientation(rawValue: Int(payload[0])) ?? .portrait
            let nalData = payload.subdata(in: 1..<payload.count)
            await forwardVideoData(
                nalData: nalData,
                rtpTimestamp: header.timestamp,
                sequenceNumber: header.sequenceNumber,
                orientation: orientation
            )
        case .fuA:
            await handleFUAFragment(payload: payload, header: header)
        case .unsupported:
            Logger.rtp.warning("Unsupported NAL unit type")
        }
    }

    private func getVideoPayloadType(from payload: Data) -> VideoPayloadType {
        let fuAIndicator = payload[0]
        let payloadType = fuAIndicator & 0x1F

        switch payloadType {
        case 0..<24:
            return .singleNal
        case 28:
            return .fuA
        default:
            return .unsupported
        }
    }
}

// MARK: - fUA Handling

extension RTPDepacketizer {
    private func handleFUAFragment(payload: Data, header: RTPHeader) async {
        guard payload.count >= 2 else {
            Logger.rtp.error("FU-A fragment too small: \(payload.count) bytes")
            return
        }

        let fuIndicator = payload[0]
        let fuHeader = payload[1]
        let isStart = (fuHeader & 0x80) != 0
        let isEnd = (fuHeader & 0x40) != 0

        if isStart {
            guard payload.count >= 3 else {
                Logger.rtp.error("FU-A start fragment too small for orientation byte")
                return
            }
            let orientation = UIDeviceOrientation(rawValue: Int(payload[2])) ?? .portrait
            let nalHeader = reconstructNALHeader(fuIndicator: fuIndicator, fuHeader: fuHeader)
            let chunkData = payload.subdata(in: 3..<payload.count)

            await handleStartFragment(
                header: header,
                nalHeader: nalHeader,
                chunkData: chunkData,
                isEnd: isEnd,
                orientation: orientation
            )
        } else {
            let chunkData = payload.subdata(in: 2..<payload.count)

            await handleContinuationFragment(
                header: header,
                chunkData: chunkData,
                isEnd: isEnd
            )
        }
    }

    private func reconstructNALHeader(fuIndicator: UInt8, fuHeader: UInt8) -> UInt8 {
        let nalType = fuHeader & 0x1F
        return (fuIndicator & 0xE0) | nalType
    }

    private func handleStartFragment(
        header: RTPHeader,
        nalHeader: UInt8,
        chunkData: Data,
        isEnd: Bool,
        orientation: UIDeviceOrientation
    ) async {
        let baseSeqNumber = header.sequenceNumber

        if isEnd {
            let cache = FragmentCache(
                fragments: [baseSeqNumber: chunkData],
                nalHeader: nalHeader,
                timestamp: header.timestamp,
                hasEnd: true,
                orientation: orientation
            )

            if let completeNAL = cache.reassemble() {
                await forwardVideoData(
                    nalData: completeNAL,
                    rtpTimestamp: header.timestamp,
                    sequenceNumber: baseSeqNumber,
                    orientation: orientation
                )
            }
            return
        }

        let startFragment = StartFragmentMetadata(
            baseSeq: baseSeqNumber,
            nalHeader: nalHeader,
            timestamp: header.timestamp,
            chunkData: chunkData,
            isEnd: false,
            orientation: orientation
        )
        await videoFragmentCache.addStartFragment(startFragment)
    }

    private func handleContinuationFragment(
        header: RTPHeader,
        chunkData: Data,
        isEnd: Bool
    ) async {
        guard let baseSeq = await videoFragmentCache.findBaseSequenceNumber(
            for: header.sequenceNumber,
            timestamp: header.timestamp
        ) else {
            Logger.rtp.warning("Orphaned FU-A fragment (seq: \(header.sequenceNumber))")
            return
        }

        await videoFragmentCache.addFragment(
            baseSeq: baseSeq,
            sequenceNumber: header.sequenceNumber,
            chunkData: chunkData,
            isEnd: isEnd
        )

        if isEnd {
            await tryReassemble(baseSeq: baseSeq, finalSeqNumber: header.sequenceNumber)
        }
    }

    private func tryReassemble(baseSeq: UInt16, finalSeqNumber: UInt16) async {
        guard let completeNal = await videoFragmentCache.checkAndReassemble(baseSeq: baseSeq)
        else {
            Logger.rtp.warning("Incomplete NAL unit dropped (base seq: \(baseSeq))")
            return
        }

        await forwardVideoData(
            nalData: completeNal.nalData,
            rtpTimestamp: completeNal.timestamp,
            sequenceNumber: finalSeqNumber,
            orientation: completeNal.orientation
        )
    }
}

// MARK: - Helpers

extension RTPDepacketizer {
    private func extractPayload(from packet: Data) -> Data {
        packet.subdata(in: RTPHeader.payloadOffset..<packet.count)
    }

    private func convertTimestamp(
        _ timestamp: UInt32,
        with timeScale: Int32 = Constants.Network.rtpTimescale32
    ) -> CMTime {
        CMTime(value: Int64(timestamp), timescale: timeScale)
    }
}
