//
//  AACDecoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

// swiftlint:disable file_length
import AVFoundation
import AudioToolbox
import CoreMedia
import OSLog

actor AACDecoder: AudioDecoding {
    // MARK: - Properties

    private var audioConverter: AudioConverterRef?
    private var inputFormat: AudioStreamBasicDescription?
    private var outputFormat: AudioStreamBasicDescription?
    private var formatDescription: CMFormatDescription?
    private var currentPresentationTime: CMTime = .zero

    init() {
        do {
            try setup()
        } catch {
            Logger.decoder.error("AACDecoder init failed: \(error)")
        }
    }
}

// MARK: - Public API

extension AACDecoder {
    func setup() throws {
        let magicCookie = Data([0x11, 0x88])
        try setupConverter(
            magicCookie: magicCookie,
            sampleRate: Constants.Audio.sampleRate,
            channelConfigFromADTS: 1
        )
    }

    func decode(_ audioData: AudioData) async -> AudioFrame? {
        let data = audioData.data
        guard !data.isEmpty else {
            Logger.decoder.error("Empty audio data")
            return nil
        }

        guard let adtsInfo = parseADTS(data: data) else {
            Logger.decoder.error("No valid ADTS frames found")
            return nil
        }

        guard let converter = audioConverter else {
            Logger.decoder.error("Decoder not initialized")
            return nil
        }

        guard let firstFrame = adtsInfo.frames.first else {
            return nil
        }

        let frameData = data.subdata(in: firstFrame.offset..<(firstFrame.offset + firstFrame.size))

        guard let pcmData = decodeAACFrame(
            frameData: frameData,
            converter: converter
        ) else {
            return nil
        }

        guard let buffer = createSampleBuffer(pcmData: pcmData, sampleRate: adtsInfo.sampleRate) else {
            return nil
        }

        return AudioFrame(
            buffer: buffer,
            timestamp: audioData.timestamp
        )
    }

    func stop() {
        if let converter = audioConverter {
            AudioConverterDispose(converter)
            audioConverter = nil
        }

        inputFormat = nil
        outputFormat = nil
        formatDescription = nil
    }

    struct PCMData {
        let buffer: UnsafeMutablePointer<UInt8>
        let size: Int
        let packetCount: UInt32
    }
}

// MARK: - ADTS Parsing

extension AACDecoder {
    private struct ADTSInfo {
        let frames: [(offset: Int, size: Int)]
        let sampleRate: Double
        let channelConfig: UInt8
    }

    private func parseADTS(data: Data) -> ADTSInfo? {
        var frames: [(offset: Int, size: Int)] = []
        var offset = 0

        while offset < data.count {
            guard offset + 7 <= data.count,
                  data[offset] == 0xFF,
                  (data[offset + 1] & 0xF0) == 0xF0 else {
                break
            }

            let frameLengthHi = UInt32(data[offset + 3] & 0x03) << 11
            let frameLengthMid = UInt32(data[offset + 4]) << 3
            let frameLengthLo = UInt32(data[offset + 5] >> 5)
            let frameLength = Int(frameLengthHi | frameLengthMid | frameLengthLo)
            let payloadSize = frameLength - 7

            if offset + frameLength > data.count {
                break
            }

            frames.append((offset: offset + 7, size: payloadSize))
            offset += frameLength
        }

        guard !frames.isEmpty else {
            return nil
        }

        let sampleRate = extractSampleRate(from: data)
        let channelConfig = extractChannelConfig(from: data)

        return ADTSInfo(
            frames: frames,
            sampleRate: sampleRate,
            channelConfig: channelConfig
        )
    }

    private func extractSampleRate(from data: Data) -> Double {
        let samplingFreqIndex = (data[2] >> 2) & 0x0F
        let samplingRates: [Double] = [
            96000, 88200, 64000, 48000, 44100, 32000,
            24000, 22050, 16000, 12000, 11025, 8000, 7350
        ]

        return (samplingFreqIndex < samplingRates.count) ?
            samplingRates[Int(samplingFreqIndex)] :
        Constants.Audio.sampleRate
    }

    private func extractChannelConfig(from data: Data) -> UInt8 {
        guard data.count >= 7 else { return 1 }

        let channelConfigHigh = (data[2] >> 1) & 0x01
        let channelConfigLow = (data[3] >> 6) & 0x03
        return (channelConfigHigh << 2) | channelConfigLow
    }
}

// MARK: - Converter Setup

extension AACDecoder {
    private func ensureConverter(sampleRate: Double, channelConfig: UInt8) -> AudioConverterRef? {
        if audioConverter == nil || inputFormat?.mSampleRate != sampleRate {
            if let oldConverter = audioConverter {
                AudioConverterDispose(oldConverter)
            }

            let magicCookie = Data([0x11, 0x88])
            do {
                try setupConverter(
                    magicCookie: magicCookie,
                    sampleRate: sampleRate,
                    channelConfigFromADTS: channelConfig
                )
            } catch {
                Logger.decoder.error("Failed to setup converter: \(error)")
                return nil
            }
        }

        return audioConverter
    }

    private func setupConverter(
        magicCookie: Data? = nil,
        sampleRate: Double,
        channelConfigFromADTS: UInt8 = 1
    ) throws {
        let channelCount = determineChannelCount(
            magicCookie: magicCookie,
            channelConfigFromADTS: channelConfigFromADTS
        )

        let inputFormat = createInputFormat(
            sampleRate: sampleRate,
            channelCount: channelCount
        )

        let outputFormat = createOutputFormat(
            sampleRate: sampleRate,
            channelCount: channelCount
        )

        var inputFormatDesc = try createInputFormatDescription(
            inputFormat: inputFormat,
            magicCookie: magicCookie
        )

        if let formatDesc = inputFormatDesc,
           let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc) {
            let refinedInputFormat = asbd.pointee
            inputFormatDesc = try createInputFormatDescription(
                inputFormat: refinedInputFormat,
                magicCookie: magicCookie
            )
        }

        let converter = try createAudioConverter(
            inputFormat: inputFormat,
            outputFormat: outputFormat
        )

        let outputFormatDesc = try createOutputFormatDescription(outputFormat: outputFormat)

        self.audioConverter = converter
        self.inputFormat = inputFormat
        self.outputFormat = outputFormat
        self.formatDescription = outputFormatDesc
    }

    private func determineChannelCount(
        magicCookie: Data?,
        channelConfigFromADTS: UInt8
    ) -> UInt32 {
        if let cookie = magicCookie, cookie.count >= 2 {
            let channelConfig = (cookie[1] >> 3) & 0x0F
            switch channelConfig {
            case 1: return 1
            case 2: return 2
            case 3: return 3
            case 4: return 4
            case 5: return 5
            case 6: return 6
            default:
                Logger.decoder.warning("Unknown channel config \(channelConfig) from ASC, using ADTS value")
                return channelConfigFromADTS == 1 ? 1 : (channelConfigFromADTS == 2 ? 2 : 1)
            }
        } else {
            if channelConfigFromADTS == 1 {
                return 1
            } else if channelConfigFromADTS == 2 {
                return 2
            } else {
                Logger.decoder.warning("Invalid channel config \(channelConfigFromADTS) from ADTS, defaulting to mono")
                return 1
            }
        }
    }

    private func createInputFormat(
        sampleRate: Double,
        channelCount: UInt32
    ) -> AudioStreamBasicDescription {
        var inputFormat = AudioStreamBasicDescription()
        inputFormat.mSampleRate = sampleRate
        inputFormat.mFormatID = kAudioFormatMPEG4AAC
        inputFormat.mFormatFlags = 0
        inputFormat.mBytesPerPacket = 0
        inputFormat.mFramesPerPacket = 1024
        inputFormat.mBytesPerFrame = 0
        inputFormat.mChannelsPerFrame = channelCount
        inputFormat.mBitsPerChannel = 0
        inputFormat.mReserved = 0
        return inputFormat
    }

    private func createOutputFormat(
        sampleRate: Double,
        channelCount: UInt32
    ) -> AudioStreamBasicDescription {
        let bytesPerFrame = channelCount * 2

        var outputFormat = AudioStreamBasicDescription()
        outputFormat.mSampleRate = sampleRate
        outputFormat.mFormatID = kAudioFormatLinearPCM
        outputFormat.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
        outputFormat.mBytesPerFrame = bytesPerFrame
        outputFormat.mFramesPerPacket = 1
        outputFormat.mBytesPerPacket = bytesPerFrame
        outputFormat.mChannelsPerFrame = channelCount
        outputFormat.mBitsPerChannel = 16
        outputFormat.mReserved = 0
        return outputFormat
    }

    private func createInputFormatDescription(
        inputFormat: AudioStreamBasicDescription,
        magicCookie: Data?
    ) throws -> CMFormatDescription? {
        var inputFormatDesc: CMFormatDescription?
        var status: OSStatus

        guard let cookie = magicCookie else {
            return nil
        }

        var formatVar = inputFormat
        status = cookie.withUnsafeBytes { cookieBytes in
            CMAudioFormatDescriptionCreate(
                allocator: kCFAllocatorDefault,
                asbd: &formatVar,
                layoutSize: 0,
                layout: nil,
                magicCookieSize: cookie.count,
                magicCookie: cookieBytes.baseAddress,
                extensions: nil,
                formatDescriptionOut: &inputFormatDesc
            )
        }

        guard status == noErr else {
            Logger.decoder.warning("Failed to create format description with magic cookie: \(status)")
            return nil
        }

        return inputFormatDesc
    }

    private func createAudioConverter(
        inputFormat: AudioStreamBasicDescription,
        outputFormat: AudioStreamBasicDescription
    ) throws -> AudioConverterRef {
        var converter: AudioConverterRef?
        var inputFormatVar = inputFormat
        var outputFormatVar = outputFormat

        let status = AudioConverterNew(&inputFormatVar, &outputFormatVar, &converter)

        guard status == noErr, let converter else {
            Logger.decoder.error("AudioConverterNew failed: \(status)")
            throw NSError(domain: "AACDecoder", code: Int(status))
        }

        var size = UInt32(MemoryLayout.stride(ofValue: outputFormatVar))
        var actualOutputFormat = outputFormatVar
        let getStatus = AudioConverterGetProperty(
            converter,
            kAudioConverterCurrentOutputStreamDescription,
            &size,
            &actualOutputFormat
        )

        guard getStatus == noErr else {
            AudioConverterDispose(converter)
            Logger.decoder.error("Failed to get output format: \(getStatus)")
            throw NSError(domain: "AACDecoder", code: Int(getStatus))
        }

        return converter
    }

    private func createOutputFormatDescription(
        outputFormat: AudioStreamBasicDescription
    ) throws -> CMFormatDescription {
        var outputFormatDesc: CMFormatDescription?
        var outputFormatVar = outputFormat

        let status = CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: &outputFormatVar,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &outputFormatDesc
        )

        guard status == noErr, let outputFormatDesc else {
            Logger.decoder.error("Failed to create output format description: \(status)")
            throw NSError(domain: "AACDecoder", code: Int(status))
        }

        return outputFormatDesc
    }
}

// MARK: - AAC Decoding

extension AACDecoder {
    private func decodeAACFrame(
        frameData: Data,
        converter: AudioConverterRef
    ) -> PCMData? {
        guard let inputFormat = inputFormat,
              let outputFormat = outputFormat else {
            Logger.decoder.error("Audio converter not available")
            return nil
        }

        let inputDataPtr = prepareInputData(
            frameData: frameData,
            inputFormat: inputFormat
        )
        guard let inputDataPtr = inputDataPtr else {
            return nil
        }
        defer {
            inputDataPtr.pointee.buffer?.deallocate()
            inputDataPtr.pointee.packetDescriptions?.deallocate()
            inputDataPtr.deallocate()
        }

        return performConversion(
            converter: converter,
            inputDataPtr: inputDataPtr,
            outputFormat: outputFormat
        )
    }

    private func prepareInputData(
        frameData: Data,
        inputFormat: AudioStreamBasicDescription
    ) -> UnsafeMutablePointer<AudioInputData>? {
        let inputBytes = UInt32(frameData.count)
        let inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: Int(inputBytes))

        frameData.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else { return }
            let typedSrc = baseAddress.bindMemory(to: UInt8.self, capacity: Int(inputBytes))
            inputBuffer.initialize(from: typedSrc, count: Int(inputBytes))
        }

        let packetDesc = AudioStreamPacketDescription(
            mStartOffset: 0,
            mVariableFramesInPacket: 0,
            mDataByteSize: UInt32(frameData.count)
        )

        let packetDescPtr = UnsafeMutablePointer<AudioStreamPacketDescription>.allocate(capacity: 1)
        packetDescPtr[0] = packetDesc

        let inputDataPtr = UnsafeMutablePointer<AudioInputData>.allocate(capacity: 1)
        var inputData = AudioInputData()
        inputData.buffer = inputBuffer
        inputData.bufferSize = inputBytes
        inputData.format = inputFormat
        inputData.packetDescriptions = packetDescPtr
        inputData.packetCount = 1
        inputData.currentPacketIndex = 0
        inputData.bufferProvided = false
        inputDataPtr.pointee = inputData

        return inputDataPtr
    }

    private func performConversion(
        converter: AudioConverterRef,
        inputDataPtr: UnsafeMutablePointer<AudioInputData>,
        outputFormat: AudioStreamBasicDescription
    ) -> PCMData? {
        let expectedOutputFrames: UInt32 = 1024
        let bytesPerFrame = outputFormat.mBytesPerFrame
        let outputBufferSize = expectedOutputFrames * bytesPerFrame

        let outputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: Int(outputBufferSize))
        defer {
            outputBuffer.deallocate()
        }

        var fillBufferList = AudioBufferList()
        fillBufferList.mNumberBuffers = 1
        fillBufferList.mBuffers.mNumberChannels = outputFormat.mChannelsPerFrame
        fillBufferList.mBuffers.mDataByteSize = outputBufferSize
        fillBufferList.mBuffers.mData = UnsafeMutableRawPointer(outputBuffer)

        var ioOutputDataPackets: UInt32 = expectedOutputFrames

        let status = AudioConverterFillComplexBuffer(
            converter,
            makeConverterCallback(),
            inputDataPtr,
            &ioOutputDataPackets,
            &fillBufferList,
            nil
        )

        guard status == noErr else {
            Logger.decoder.error("AudioConverterFillComplexBuffer error: \(status)")
            return nil
        }

        guard ioOutputDataPackets > 0 else {
            return nil
        }

        let actualOutputBytes = Int(ioOutputDataPackets * bytesPerFrame)
        let resultBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: actualOutputBytes)
        resultBuffer.initialize(from: outputBuffer, count: actualOutputBytes)

        return PCMData(
            buffer: resultBuffer,
            size: actualOutputBytes,
            packetCount: ioOutputDataPackets
        )
    }
}

// MARK: - Callback

extension AACDecoder {
    private struct AudioInputData {
        var buffer: UnsafeMutablePointer<UInt8>?
        var bufferSize: UInt32 = 0
        var format: AudioStreamBasicDescription = AudioStreamBasicDescription()
        var packetDescriptions: UnsafeMutablePointer<AudioStreamPacketDescription>?
        var packetCount: Int = 0
        var currentPacketIndex: Int = 0
        var bufferProvided: Bool = false
    }

    private func makeConverterCallback() -> AudioConverterComplexInputDataProc {
        { (_, ioNumberDataPackets, ioData, outDataPacketDescription, inUserData) -> OSStatus in
            guard let userData = inUserData else {
                return -20942
            }

            let inputData = userData.assumingMemoryBound(to: AudioInputData.self)

            if inputData.pointee.bufferProvided {
                ioNumberDataPackets.pointee = 0
                return noErr
            }

            guard let baseAddress = inputData.pointee.buffer,
                  let packetDescs = inputData.pointee.packetDescriptions else {
                return -1
            }

            let totalPackets = inputData.pointee.packetCount
            guard totalPackets == 1 else {
                ioNumberDataPackets.pointee = 0
                return noErr
            }

            let packetDesc = packetDescs[0]
            let dataStart = Int(packetDesc.mStartOffset)
            let packetSize = Int(packetDesc.mDataByteSize)

            let ioDataPtr = UnsafeMutableAudioBufferListPointer(ioData)
            ioDataPtr[0].mData = UnsafeMutableRawPointer(baseAddress.advanced(by: dataStart))
            ioDataPtr[0].mDataByteSize = UInt32(packetSize)
            ioDataPtr[0].mNumberChannels = inputData.pointee.format.mChannelsPerFrame

            if let outPacketDescPointer = outDataPacketDescription,
               let outPacketDescArray = outPacketDescPointer.pointee {
                outPacketDescArray[0] = AudioStreamPacketDescription(
                    mStartOffset: 0,
                    mVariableFramesInPacket: packetDesc.mVariableFramesInPacket,
                    mDataByteSize: packetDesc.mDataByteSize
                )
            }

            inputData.pointee.bufferProvided = true
            ioNumberDataPackets.pointee = 1

            return noErr
        }
    }
}

// MARK: - Sample Buffer Creation

extension AACDecoder {
    private func createSampleBuffer(pcmData: PCMData, sampleRate: Double) -> CMSampleBuffer? {
        defer {
            pcmData.buffer.deallocate()
        }

        guard outputFormat != nil, let formatDesc = formatDescription else {
            Logger.decoder.error("Format description not available")
            return nil
        }

        let pcmBlockBuffer = createPCMBlockBuffer(
            data: pcmData.buffer,
            size: pcmData.size
        )

        guard let pcmBlockBuffer else {
            return nil
        }

        let frameCount = Int(pcmData.packetCount)
        let bufferDuration = CMTime(
            value: CMTimeValue(frameCount),
            timescale: CMTimeScale(sampleRate)
        )

        let sampleDuration = CMTime(
            value: 1,
            timescale: CMTimeScale(sampleRate)
        )

        var timing = CMSampleTimingInfo(
            duration: sampleDuration,
            presentationTimeStamp: currentPresentationTime,
            decodeTimeStamp: .invalid
        )

        currentPresentationTime = CMTimeAdd(currentPresentationTime, bufferDuration)

        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: pcmBlockBuffer,
            formatDescription: formatDesc,
            sampleCount: frameCount,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 0,
            sampleSizeArray: nil,
            sampleBufferOut: &sampleBuffer
        )

        guard status == noErr, let sampleBuffer else {
            Logger.decoder.error("Failed to create sample buffer: \(status)")
            return nil
        }

        return sampleBuffer
    }

    private func createPCMBlockBuffer(
        data: UnsafeMutablePointer<UInt8>,
        size: Int
    ) -> CMBlockBuffer? {
        var pcmBlockBuffer: CMBlockBuffer?

        let status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: size,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: size,
            flags: 0,
            blockBufferOut: &pcmBlockBuffer
        )

        guard status == noErr, let pcmBlockBuffer else {
            Logger.decoder.error("Failed to create PCM block buffer: \(status)")
            return nil
        }

        let copyStatus = CMBlockBufferReplaceDataBytes(
            with: data,
            blockBuffer: pcmBlockBuffer,
            offsetIntoDestination: 0,
            dataLength: size
        )

        guard copyStatus == noErr else {
            Logger.decoder.error("Failed to copy PCM data to block buffer: \(copyStatus)")
            return nil
        }

        return pcmBlockBuffer
    }
}
