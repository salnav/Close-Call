//
//  RTPPacketizer.swift
//  Close Call
//

import AVKit
import OSLog

class RTPPacketizer: Packetizing {
    private let fuA = UInt8(28)
    /// MTU (1200) - RTP header (12) - FU-A header (2) = 1186
    private let maxNALFragmentSize = 1186
    private let ssrc: UInt32 = .random(in: 0...UInt32.max)

    private let videoSequenceNumber = RTPSequenceNumberGenerator()
    private let audioSequenceNumber = RTPSequenceNumberGenerator()

    func packetize(
        _ data: Data,
        timestamp: CMTime,
        payloadType: RTPPayloadType,
        orientation: UIDeviceOrientation? = nil
    ) async -> [Data] {
        let timestamp = convertTimestamp(timestamp)

        var packetPayload = data
        if payloadType == .video, let orientation {
            var payload = Data()
            payload.append(UInt8(orientation.rawValue))
            payload.append(data)
            packetPayload = payload
        }

        if packetPayload.count <= maxNALFragmentSize {
            let packet = await createSinglePacket(from: packetPayload, of: timestamp, for: payloadType)
            return [packet]
        }

        guard payloadType == .video else {
            Logger.rtp.error("Attempting to fragment audio packet (Audio buffer too large)")
            return []
        }
        return await fragmentNALWithFUA(nalUnit: packetPayload, timestamp: timestamp)
    }

    private func convertTimestamp(
        _ timestamp: CMTime,
        with timeScale: Int64 = Constants.Network.rtpTimescale
    ) -> UInt32 {
        let timestampNanos = Int64(timestamp.seconds * Double(timeScale))
        let rtpTimestamp = UInt32(timestampNanos % Int64(UInt32.max))
        return rtpTimestamp
    }

    private func createSinglePacket(
        from payload: Data,
        of timestamp: UInt32,
        for payloadType: RTPPayloadType
    ) async -> Data {
        let sequenceNumber = await getSequenceNumber(for: payloadType)
        let rtpHeader = RTPHeader(
            payloadType: payloadType,
            sequenceNumber: sequenceNumber,
            timestamp: timestamp,
            ssrc: ssrc
        )

        var packetData = rtpHeader.encode()
        packetData.append(payload)
        return packetData
    }

    private func getSequenceNumber(for payloadType: RTPPayloadType) async -> UInt16 {
        return await payloadType == .video ? videoSequenceNumber.next() : audioSequenceNumber.next()
    }

    private func fragmentNALWithFUA(nalUnit: Data, timestamp: UInt32) async -> [Data] {
        let payloadType: RTPPayloadType = .video

        let orientationByte = nalUnit[0]
        let actualNALUnit = nalUnit.subdata(in: 1..<nalUnit.count)

        let nalHeader = actualNALUnit[0]
        let nalPayload = actualNALUnit.subdata(in: 1..<actualNALUnit.count)

        let chunks = splitIntoChunks(nalPayload, chunkSize: maxNALFragmentSize)
        var packets: [Data] = []

        for (index, chunk) in chunks.enumerated() {
            let isFirst = (index == 0)
            let isLast = (index == chunks.count - 1)

            // FU-A structure:
            // Byte 0: FU indicator (F | NRI | Type = 28)
            // Byte 1: FU header (S | E | R | Type)
            let fuIndicator = (nalHeader & 0xE0) | fuA

            // NAL unit type (lower 5 bits)
            var fuHeader: UInt8 = nalHeader & 0x1F
            if isFirst {
                fuHeader |= 0x80
            }
            if isLast {
                fuHeader |= 0x40
            }

            let sequenceNumber = await videoSequenceNumber.next()

            let rtpHeader = RTPHeader(
                payloadType: payloadType,
                sequenceNumber: sequenceNumber,
                timestamp: timestamp,
                ssrc: ssrc
            )

            var packetData = rtpHeader.encode()
            packetData.append(fuIndicator)
            packetData.append(fuHeader)

            if isFirst {
                packetData.append(orientationByte)
            }
            packetData.append(chunk)
            packets.append(packetData)
        }
        return packets
    }

    private func splitIntoChunks(_ data: Data, chunkSize: Int) -> [Data] {
        var chunks: [Data] = []
        var offset = 0

        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            chunks.append(data.subdata(in: offset..<end))
            offset = end
        }

        return chunks
    }
}
