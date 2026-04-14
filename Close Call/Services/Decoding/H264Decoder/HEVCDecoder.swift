//
//  HEVCDecoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/5/25.
//

// swiftlint:disable file_length
import VideoToolbox
import CoreMedia
import AVKit
import OSLog

actor HEVCDecoder {
    private typealias DecodeContinuation = CheckedContinuation<(status: OSStatus, imageBuffer: CVPixelBuffer?), Never>

    // MARK: - Errors

    private enum DecoderError: Error {
        case sessionCreationFailed(OSStatus)
        case formatDescriptionCreationFailed(OSStatus)
    }

    // MARK: - Properties

    private var decompressionSession: VTDecompressionSession?
    private var formatDescription: CMFormatDescription?
    private var vps: Data?
    private var sps: Data?
    private var pps: Data?

    private var frameBuffer: [CMTime: [UInt16: Data]] = [:]
    private var frameOrientations: [CMTime: UIDeviceOrientation] = [:]
    private var lastDecodedTimestamp: CMTime?

    nonisolated(unsafe) private var currentDecodingContinuation: DecodeContinuation?

    weak var delegate: VideoDecoderDelegate?
}

// MARK: - Public API

extension HEVCDecoder: VideoDecoding {
    // Not needed because converter lazily initialized
    // with parameter sets
    func setup() throws {}

    func setDelegate(_ delegate: VideoDecoderDelegate?) {
        self.delegate = delegate
    }

    func decode(_ videoData: VideoData) async {
        let timestamp = videoData.timestamp
        frameOrientations[timestamp] = videoData.orientation
        await routeNALUnit(nalUnit: videoData.nalData, timestamp: timestamp, sequenceNumber: videoData.sequenceNumber)
    }
}

// MARK: - NAL Unit Routing

extension HEVCDecoder {
    private enum NALUnitType {
        case parameterSet(UInt8)
        case sei
        case frameData
    }

    private func routeNALUnit(nalUnit: Data, timestamp: CMTime, sequenceNumber: UInt16) async {
        let nalType = getNALType(from: nalUnit)

        switch nalType {
        case .frameData:
            await handleFrameNAL(nalUnit: nalUnit, timestamp: timestamp, sequenceNumber: sequenceNumber)
        case .parameterSet(let type):
            await handleParameterSet(nalUnit: nalUnit, type: type)
        case .sei:
            break
        }
    }

    private func getNALType(from nalUnit: Data) -> NALUnitType {
        let nalType = nalUnit.first.map { ($0 >> 1) & 0x3F } ?? 0

        switch nalType {
        case 32, 33, 34:
            return .parameterSet(nalType)
        case 39, 40:
            return .sei
        default:
            return .frameData
        }
    }
}

// MARK: - Parameter Set Handling

extension HEVCDecoder {
    private func handleParameterSet(nalUnit: Data, type: UInt8) async {
        if type == 32 {
            vps = nalUnit
        } else if type == 33 {
            sps = nalUnit
        } else if type == 34 {
            pps = nalUnit
        }

        guard formatDescription == nil, let vps, let sps, let pps else {
            return
        }

        do {
            try createFormatDescription(from: vps, sps: sps, pps: pps)
            try createDecompressionSession()
        } catch {
            Logger.decoder.error("Failed to setup decoder: \(error)")
        }
    }
}

// MARK: - Frame Buffering

extension HEVCDecoder {
    private func handleFrameNAL(nalUnit: Data, timestamp: CMTime, sequenceNumber: UInt16) async {
        guard formatDescription != nil, decompressionSession != nil else {
            let nalType = nalUnit.first.map { ($0 >> 1) & 0x3F } ?? 0
            Logger.decoder.warning("Cannot buffer NAL type \(nalType). Decoder not initialized (need SPS/PPS first)")
            return
        }

        if let lastTimestamp = lastDecodedTimestamp, lastTimestamp != timestamp {
            await decodePreviousFrame(lastTimestamp: lastTimestamp, newTimestamp: timestamp)
        }

        bufferNALUnit(nalUnit: nalUnit, timestamp: timestamp, sequenceNumber: sequenceNumber)
    }

    private func decodePreviousFrame(lastTimestamp: CMTime, newTimestamp: CMTime) async {
        guard let previousFrame = frameBuffer[lastTimestamp] else {
            return
        }

        await decodeCompleteFrame(nalUnits: previousFrame, timestamp: lastTimestamp)
        frameBuffer.removeValue(forKey: lastTimestamp)
    }

    private func bufferNALUnit(nalUnit: Data, timestamp: CMTime, sequenceNumber: UInt16) {
        if frameBuffer[timestamp] == nil {
            frameBuffer[timestamp] = [:]
            lastDecodedTimestamp = timestamp
        }
        frameBuffer[timestamp]?[sequenceNumber] = nalUnit
    }

}

// MARK: - Frame Decoding

extension HEVCDecoder {
    private func decodeCompleteFrame(nalUnits: [UInt16: Data], timestamp: CMTime) async {
        guard let session = decompressionSession else {
            Logger.decoder.error("No decompression session available")
            return
        }

        let avccData = convertToAVCC(nalUnits: nalUnits)

        guard let pixelBuffer = await decodeFrame(avccData, session: session) else {
            Logger.decoder.error("Failed to decode frame from \(avccData.count) bytes of AVCC data")
            frameOrientations.removeValue(forKey: timestamp)
            return
        }

        let orientation = frameOrientations[timestamp] ?? .portrait
        frameOrientations.removeValue(forKey: timestamp)

        let videoFrame = VideoFrame(
            pixelBuffer: pixelBuffer,
            timestamp: timestamp,
            orientation: orientation
        )
        delegate?.didDecodeFrame(videoFrame)
    }

    private func convertToAVCC(nalUnits: [UInt16: Data]) -> Data {
        let sortedNALUnits = nalUnits.sorted { $0.key < $1.key }.map { $0.value }

        var avccData = Data()
        for nalUnit in sortedNALUnits {
            var length = UInt32(nalUnit.count).bigEndian
            avccData.append(Data(bytes: &length, count: 4))
            avccData.append(nalUnit)
        }

        return avccData
    }
}

// MARK: - Setup Helpers

extension HEVCDecoder {
    private func createOutputCallback() -> VTDecompressionOutputCallback {
        let callback: VTDecompressionOutputCallback = { refCon, _, status, _, imageBuffer, _, _ in
            guard let refCon else { return }
            let decoder = Unmanaged<HEVCDecoder>.fromOpaque(refCon).takeUnretainedValue()
            guard let continuation = decoder.currentDecodingContinuation else {
                return
            }
            decoder.currentDecodingContinuation = nil
            continuation.resume(returning: (status: status, imageBuffer: imageBuffer))
        }
        return callback
    }

    private func createDecompressionSession() throws {
        guard let formatDescription = formatDescription else {
            Logger.decoder.error("No format description")
            throw DecoderError.sessionCreationFailed(-1)
        }

        let destinationPixelBufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]

        var session: VTDecompressionSession?
        var callbackRecord = VTDecompressionOutputCallbackRecord(
            decompressionOutputCallback: createOutputCallback(),
            decompressionOutputRefCon: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        )

        let status = VTDecompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            formatDescription: formatDescription,
            decoderSpecification: nil,
            imageBufferAttributes: destinationPixelBufferAttributes as CFDictionary,
            outputCallback: &callbackRecord,
            decompressionSessionOut: &session
        )

        guard status == noErr, let session else {
            Logger.decoder.error("Failed to create decoder session: \(status)")
            throw DecoderError.sessionCreationFailed(status)
        }

        self.decompressionSession = session
    }

    private func createFormatDescription(from vps: Data, sps: Data, pps: Data) throws {
        let parameterSets = [vps, sps, pps]
        let sizes = [vps.count, sps.count, pps.count]

        var formatDesc: CMFormatDescription?
        var status: OSStatus = noErr
        vps.withUnsafeBytes { vpsBytes in
            sps.withUnsafeBytes { spsBytes in
                pps.withUnsafeBytes { ppsBytes in
                    guard let vpsPointer = vpsBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                          let spsPointer = spsBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                          let ppsPointer = ppsBytes.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                        status = -1
                        return
                    }

                    let pointers = [vpsPointer, spsPointer, ppsPointer]

                    sizes.withUnsafeBufferPointer { sizesBuf in
                        pointers.withUnsafeBufferPointer { ptrsBuf in
                            guard let sizesPtr = sizesBuf.baseAddress,
                                  let ptrsPtr = ptrsBuf.baseAddress else {
                                status = -1
                                return
                            }
                            status = CMVideoFormatDescriptionCreateFromHEVCParameterSets(
                                allocator: kCFAllocatorDefault,
                                parameterSetCount: parameterSets.count,
                                parameterSetPointers: ptrsPtr,
                                parameterSetSizes: sizesPtr,
                                nalUnitHeaderLength: 4,
                                extensions: nil,
                                formatDescriptionOut: &formatDesc
                            )
                        }
                    }
                }
            }
        }

        guard status == noErr, let formatDesc else {
            Logger.decoder.error("Failed to create format description: \(status)")
            throw DecoderError.formatDescriptionCreationFailed(status)
        }

        self.formatDescription = formatDesc
    }
}

// MARK: - Frame Processing

extension HEVCDecoder {
    private func decodeFrame(
        _ avccData: Data,
        session: VTDecompressionSession
    ) async -> CVPixelBuffer? {
        guard !avccData.isEmpty else { return nil }

        guard let blockBuffer = makeBlockBuffer(from: avccData) else { return nil }

        guard let sampleBuffer = makeSampleBuffer(blockBuffer: blockBuffer, size: avccData.count) else { return nil }

        let (status, imageBuffer) = await decodeFrame(session: session, sampleBuffer: sampleBuffer)
        currentDecodingContinuation = nil

        guard status == noErr else {
            Logger.decoder.error("Decoding error: \(status)")
            return nil
        }

        guard let imageBuffer else {
            Logger.decoder.error("No image buffer")
            return nil
        }

        return imageBuffer
    }

    private func decodeFrame(
        session: VTDecompressionSession,
        sampleBuffer: CMSampleBuffer
    ) async -> (OSStatus, CVPixelBuffer?) {
        await withCheckedContinuation { (continuation: DecodeContinuation) in
            currentDecodingContinuation = continuation
            var flagsOut = VTDecodeInfoFlags()
            let status = VTDecompressionSessionDecodeFrame(
                session,
                sampleBuffer: sampleBuffer,
                flags: [],
                frameRefcon: nil,
                infoFlagsOut: &flagsOut
            )

            guard status == noErr else {
                Logger.decoder.error("Decode frame failed immediately: \(status)")
                currentDecodingContinuation = nil
                continuation.resume(returning: (status: status, imageBuffer: nil))
                return
            }
        }
    }

    private func makeBlockBuffer(from data: Data) -> CMBlockBuffer? {
        var blockBuffer: CMBlockBuffer?
        let status = data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> OSStatus in
            guard buffer.baseAddress != nil else { return -1 }
            return CMBlockBufferCreateWithMemoryBlock(
                allocator: kCFAllocatorDefault,
                memoryBlock: nil,
                blockLength: data.count,
                blockAllocator: kCFAllocatorDefault,
                customBlockSource: nil,
                offsetToData: 0,
                dataLength: data.count,
                flags: 0,
                blockBufferOut: &blockBuffer
            )
        }

        guard status == kCMBlockBufferNoErr, let blockBuffer else {
            Logger.decoder.error("Failed to create block buffer: \(status)")
            return nil
        }

        loadBlockBuffer(blockBuffer, with: data)
        return blockBuffer
    }

    private func makeSampleBuffer(blockBuffer: CMBlockBuffer, size: Int) -> CMSampleBuffer? {
        var sampleBuffer: CMSampleBuffer?
        var sampleSizeArray = [size]
        let createStatus = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            formatDescription: formatDescription,
            sampleCount: 1,
            sampleTimingEntryCount: 0,
            sampleTimingArray: nil,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSizeArray,
            sampleBufferOut: &sampleBuffer
        )

        guard createStatus == noErr, let sampleBuffer else {
            Logger.decoder.error("Failed to create sample buffer: \(createStatus)")
            return nil
        }
        return sampleBuffer
    }

    private func loadBlockBuffer(_ blockBuffer: CMBlockBuffer, with data: Data) {
        data.withUnsafeBytes { buffer in
            if let bufferAddress = buffer.baseAddress {
                CMBlockBufferReplaceDataBytes(
                    with: bufferAddress,
                    blockBuffer: blockBuffer,
                    offsetIntoDestination: 0,
                    dataLength: data.count
                )
            }
        }
    }
}
