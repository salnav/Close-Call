//
//  HEVCEncoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/7/25.
//

import VideoToolbox
import CoreMedia
import AVFoundation
import OSLog

actor HEVCEncoder {
    private typealias EncodeContinuation = CheckedContinuation<(status: OSStatus, sampleBuffer: CMSampleBuffer?), Never>
    private enum EncoderError: Error {
        case sessionCreationFailed(OSStatus)
    }

    private var compressionSession: VTCompressionSession?
    private var vps: Data?
    private var sps: Data?
    private var pps: Data?

    nonisolated(unsafe) private var currentEncodingContinuation: EncodeContinuation?

    private let width: Int32
    private let height: Int32
    private let fps: Int32
    private let bitrate: Int

    init(
        width: Int32 = Constants.Video.encoderWidth,
        height: Int32 = Constants.Video.encoderHeight,
        fps: Int32 = Constants.Video.frameRateTimescale,
        bitrate: Int = Constants.Video.bitrate
    ) {
        self.width = width
        self.height = height
        self.fps = fps
        self.bitrate = bitrate
    }
}

// MARK: - Public API

extension HEVCEncoder: VideoEncoding {
    func setup() throws {
        let session = try createCompressionSession()
        try configureEncoder(for: session)
        VTCompressionSessionPrepareToEncodeFrames(session)

        self.compressionSession = session
    }

    func encode(_ videoFrame: VideoFrame) async -> (nalUnits: [Data], timestamp: CMTime)? {
        guard let compressionSession else {
            Logger.encoder.error("Encoder not setup")
            return nil
        }
        let presentationTimeStamp = convertTimeStamp(videoFrame.timestamp)
        let (status, sampleBuffer) = await compressFrame(
            session: compressionSession,
            imageBuffer: videoFrame.pixelBuffer,
            presentationTimeStamp: presentationTimeStamp
        )
        return extractNALUnits(status: status, sampleBuffer: sampleBuffer)
    }

    func stop() {
        guard let compressionSession else {
            Logger.encoder.info("Session already nil")
            return
        }
        VTCompressionSessionCompleteFrames(compressionSession, untilPresentationTimeStamp: CMTime.invalid)
        VTCompressionSessionInvalidate(compressionSession)
        self.compressionSession = nil
        vps = nil
        sps = nil
        pps = nil
        currentEncodingContinuation = nil
    }
}

// MARK: - Setup Helpers

extension HEVCEncoder {
    private func compressFrame(
        session: VTCompressionSession,
        imageBuffer: CVImageBuffer,
        presentationTimeStamp: CMTime
    ) async -> (OSStatus, CMSampleBuffer?) {
        await withCheckedContinuation { (continuation: EncodeContinuation) in
            currentEncodingContinuation = continuation
            let status = VTCompressionSessionEncodeFrame(
                session,
                imageBuffer: imageBuffer,
                presentationTimeStamp: presentationTimeStamp,
                duration: CMTime.invalid,
                frameProperties: nil,
                sourceFrameRefcon: nil,
                infoFlagsOut: nil
            )
            guard status == noErr else {
                Logger.encoder.error("Encode frame failed: \(status)")
                currentEncodingContinuation = nil
                continuation.resume(returning: (status: status, sampleBuffer: nil))
                return
            }
        }
    }

    private func createOutputCallback() -> VTCompressionOutputCallback {
        let callback: VTCompressionOutputCallback = { refCon, _, status, _, sampleBuffer in
            guard let refCon else { return }
            let encoder = Unmanaged<HEVCEncoder>.fromOpaque(refCon).takeUnretainedValue()
            guard let continuation = encoder.currentEncodingContinuation else { return }
            encoder.currentEncodingContinuation = nil
            continuation.resume(returning: (status: status, sampleBuffer: sampleBuffer))
        }
        return callback
    }

    private func createCompressionSession() throws -> VTCompressionSession {
        var session: VTCompressionSession?

        let encoderSpecifications: CFDictionary = [
            kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder: true,
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true
        ] as CFDictionary
        let callback = createOutputCallback()
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: width,
            height: height,
            codecType: kCMVideoCodecType_HEVC,
            encoderSpecification: encoderSpecifications,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: callback,
            refcon: Unmanaged.passUnretained(self).toOpaque(),
            compressionSessionOut: &session
        )

        guard status == noErr, let session else {
            Logger.encoder.error("Failed to create compression session: \(status)")
            throw EncoderError.sessionCreationFailed(status)
        }
        return session
    }

    private func configureEncoder(for session: VTCompressionSession) throws {
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(
            session,
            key: kVTCompressionPropertyKey_ProfileLevel,
            value: kVTProfileLevel_HEVC_Main_AutoLevel
        )
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: fps * 2 as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: fps as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)

        let dataRateLimits = computeDataRateLimits(for: bitrate)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_DataRateLimits, value: dataRateLimits as CFArray)
    }

    private func computeDataRateLimits(for bitrate: Int) -> [NSNumber] {
        let bytesPerSecond = NSNumber(value: bitrate / 8)
        let oneSecond = NSNumber(value: 1)
        return [bytesPerSecond, oneSecond]
    }
}

// MARK: - Frame Processing

extension HEVCEncoder {
    private func convertTimeStamp(_ timestamp: CMTime) -> CMTime {
        guard timestamp == CMTime.zero else {
            return timestamp
        }
        return CMTime(
            value: CMTimeValue(Date().timeIntervalSince1970 * Constants.Network.rtpTimescaleDouble),
            timescale: Constants.Network.rtpTimescale32
        )
    }

    private func extractNALUnits(
        status: OSStatus,
        sampleBuffer:
        CMSampleBuffer?
    ) -> (nalUnits: [Data], timestamp: CMTime)? {
        guard status == noErr else {
            Logger.encoder.error("Encoding error: \(status)")
            return nil
        }

        guard let sampleBuffer else {
            Logger.encoder.error("No sample buffer")
            return nil
        }

        guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            Logger.encoder.error("No data buffer")
            return nil
        }

        let isKeyFrame = isKeyFrame(sampleBuffer: sampleBuffer)
        if isKeyFrame {
            extractParameterSets(from: sampleBuffer)
        }

        var nalUnits: [Data] = []

        if isKeyFrame, let vps, let sps, let pps {
            nalUnits.append(vps)
            nalUnits.append(sps)
            nalUnits.append(pps)
        }

        var length: Int = 0
        var totalLength: Int = 0
        var dataPointer: UnsafeMutablePointer<Int8>?

        let status = CMBlockBufferGetDataPointer(
            dataBuffer,
            atOffset: 0,
            lengthAtOffsetOut: &length,
            totalLengthOut: &totalLength,
            dataPointerOut: &dataPointer
        )

        guard status == noErr, let dataPointer else {
            return (nalUnits: nalUnits, timestamp: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        }

        var offset = 0
        while offset < totalLength {
            var nalLength: UInt32 = 0
            memcpy(&nalLength, dataPointer.advanced(by: offset), 4)
            nalLength = UInt32(bigEndian: nalLength)

            let nalData = Data(bytes: dataPointer.advanced(by: offset + 4), count: Int(nalLength))
            nalUnits.append(nalData)

            offset += 4 + Int(nalLength)
        }

        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        return (nalUnits: nalUnits, timestamp: timestamp)
    }

    private func isKeyFrame(sampleBuffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(
            sampleBuffer,
            createIfNecessary: false
        ), let attachmentsArray = attachments as? [[CFString: Any]] else {
            return false
        }
        guard let firstAttachment = attachmentsArray.first else {
            return false
        }
        return firstAttachment[kCMSampleAttachmentKey_NotSync] == nil
    }

    private func extractParameterSets(from sampleBuffer: CMSampleBuffer) {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            return
        }

        var vpsSize: Int = 0
        var vpsCount: Int = 0
        var vpsNALUnit: UnsafePointer<UInt8>?

        var spsSize: Int = 0
        var spsCount: Int = 0
        var spsNALUnit: UnsafePointer<UInt8>?

        var ppsSize: Int = 0
        var ppsCount: Int = 0
        var ppsNALUnit: UnsafePointer<UInt8>?

        let vpsStatus = CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
            formatDescription,
            parameterSetIndex: 0,
            parameterSetPointerOut: &vpsNALUnit,
            parameterSetSizeOut: &vpsSize,
            parameterSetCountOut: &vpsCount,
            nalUnitHeaderLengthOut: nil
        )

        let spsStatus = CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
            formatDescription,
            parameterSetIndex: 1,
            parameterSetPointerOut: &spsNALUnit,
            parameterSetSizeOut: &spsSize,
            parameterSetCountOut: &spsCount,
            nalUnitHeaderLengthOut: nil
        )

        let ppsStatus = CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
            formatDescription,
            parameterSetIndex: 2,
            parameterSetPointerOut: &ppsNALUnit,
            parameterSetSizeOut: &ppsSize,
            parameterSetCountOut: &ppsCount,
            nalUnitHeaderLengthOut: nil
        )

        if vpsStatus == noErr, let vpsNALUnit {
            vps = Data(bytes: vpsNALUnit, count: vpsSize)
        }

        if spsStatus == noErr, let spsNALUnit {
            sps = Data(bytes: spsNALUnit, count: spsSize)
        }

        if ppsStatus == noErr, let ppsNALUnit {
            pps = Data(bytes: ppsNALUnit, count: ppsSize)
        }
    }
}
