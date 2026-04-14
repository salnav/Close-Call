//
//  AACEncoder.swift
//  Close Call
//
//  Created by Salman Navroz on 11/9/25.
//

// swiftlint:disable file_length
import Foundation
import AVFoundation
import AudioToolbox
import CoreMedia
import OSLog

actor AACEncoder {
    // MARK: - Properties

    private var audioConverter: AudioConverterRef?
    private var inputFormat: AudioStreamBasicDescription?
    private var outputFormat: AudioStreamBasicDescription?

    private var frameBuffer = Data()
    private var framesInBuffer: Int = 0
}

// MARK: - Public API

extension AACEncoder: AudioEncoding {
    func setup() throws {
        let format = AudioStreamBasicDescription(
            mSampleRate: Constants.Audio.sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 2,
            mFramesPerPacket: 1,
            mBytesPerFrame: 2,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 16,
            mReserved: 0
        )

        do {
            try setupConverter(inputFormat: format)
        } catch {
            Logger.encoder.error("AACEncoder init failed: \(error)")
        }
    }

    func encode(_ audioFrame: AudioFrame) async -> AudioData? {
        guard let formatDescription = CMSampleBufferGetFormatDescription(audioFrame.buffer) else {
            Logger.encoder.error("No format description in sample buffer")
            return nil
        }

        guard let inputFormatPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription) else {
            Logger.encoder.error("Failed to get audio stream basic description")
            return nil
        }

        let sourceFormat = inputFormatPtr.pointee
        guard sourceFormat.mFormatID == kAudioFormatLinearPCM else {
            Logger.encoder.error("Input format is not linear PCM: \(sourceFormat.mFormatID)")
            return nil
        }

        guard let converter = ensureConverter(inputFormat: sourceFormat) else {
            return nil
        }

        guard let audioBufferList = extractAudioBufferList(from: audioFrame.buffer) else {
            return nil
        }

        guard let inputFormat else {
            Logger.encoder.error("Input format not available")
            return nil
        }

        let bytesPerFrame = Int(inputFormat.mBytesPerFrame)
        let inputBytes = Int(audioBufferList.pointee.mBuffers.mDataByteSize)
        let inputFrames = inputBytes / bytesPerFrame

        guard let inputDataPointer = audioBufferList.pointee.mBuffers.mData else {
            audioBufferList.deallocate()
            Logger.encoder.error("Input data pointer is nil")
            return nil
        }

        let inputData = Data(bytes: inputDataPointer, count: inputBytes)
        frameBuffer.append(inputData)
        framesInBuffer += inputFrames

        audioBufferList.deallocate()

        let aacFramesPerPacket = 1024
        guard framesInBuffer >= aacFramesPerPacket else {
            return nil
        }

        return await encodeNextPacket(
            converter: converter,
            inputFormat: inputFormat,
            bytesPerFrame: bytesPerFrame,
            timestamp: audioFrame.timestamp
        )
    }

    func stop() {
        if let converter = audioConverter {
            AudioConverterDispose(converter)
            audioConverter = nil
        }

        inputFormat = nil
        outputFormat = nil

        frameBuffer.removeAll()
        framesInBuffer = 0
    }
}

// MARK: - Format Extraction

extension AACEncoder {
    private func extractAudioBufferList(from sampleBuffer: CMSampleBuffer) -> UnsafeMutablePointer<AudioBufferList>? {
        var bufferListSize = 0
        var status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: &bufferListSize,
            bufferListOut: nil,
            bufferListSize: 0,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: nil
        )

        guard status == noErr, bufferListSize > 0 else {
            Logger.encoder.error("Failed to get audio buffer list size: \(status)")
            return nil
        }

        let bufferListPointer = UnsafeMutablePointer<AudioBufferList>.allocate(capacity: 1)
        bufferListPointer.initialize(to: AudioBufferList(
            mNumberBuffers: 0,
            mBuffers: AudioBuffer(mNumberChannels: 0, mDataByteSize: 0, mData: nil)
        ))

        var blockBuffer: CMBlockBuffer?

        status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: bufferListPointer,
            bufferListSize: bufferListSize,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: &blockBuffer
        )

        guard status == noErr,
              bufferListPointer.pointee.mNumberBuffers > 0,
              bufferListPointer.pointee.mBuffers.mDataByteSize > 0,
              bufferListPointer.pointee.mBuffers.mData != nil else {
            bufferListPointer.deallocate()
            Logger.encoder.error("Failed to get audio buffer list: \(status)")
            return nil
        }

        return bufferListPointer
    }
}

// MARK: - Converter Setup

extension AACEncoder {
    private func ensureConverter(inputFormat: AudioStreamBasicDescription) -> AudioConverterRef? {
        if audioConverter == nil ||
           self.inputFormat?.mSampleRate != inputFormat.mSampleRate ||
           self.inputFormat?.mChannelsPerFrame != inputFormat.mChannelsPerFrame {
            if let oldConverter = audioConverter {
                AudioConverterDispose(oldConverter)
                audioConverter = nil
            }

            do {
                try setupConverter(inputFormat: inputFormat)
            } catch {
                Logger.encoder.error("Failed to setup converter: \(error)")
                return nil
            }
        }

        return audioConverter
    }

    private func setupConverter(inputFormat: AudioStreamBasicDescription) throws {
        let destinationFormat = createAACOutputFormat(from: inputFormat)

        var destinationFormatVar = destinationFormat
        var sourceFormat = inputFormat

        var size = UInt32(MemoryLayout.stride(ofValue: destinationFormatVar))
        var status = AudioFormatGetProperty(
            kAudioFormatProperty_FormatInfo,
            0,
            nil,
            &size,
            &destinationFormatVar
        )

        guard status == noErr else {
            Logger.encoder.error("AudioFormatGetProperty couldn't fill out the destination data format: \(status)")
            throw NSError(
                domain: "AACEncoder",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Failed to get format info"]
            )
        }

        var converter: AudioConverterRef?
        status = AudioConverterNew(&sourceFormat, &destinationFormatVar, &converter)

        guard status == noErr, let converter else {
            Logger.encoder.error("AudioConverterNew failed: \(status)")
            throw NSError(
                domain: "AACEncoder",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Failed to create audio converter"]
            )
        }

        try configureConverter(converter: converter, destinationFormat: &destinationFormatVar)

        let (finalInputFormat, finalOutputFormat) = try getConverterFormats(
            converter: converter,
            inputFormat: sourceFormat
        )

        self.audioConverter = converter
        self.inputFormat = finalInputFormat
        self.outputFormat = finalOutputFormat

        frameBuffer.removeAll()
        framesInBuffer = 0
    }

    private func createAACOutputFormat(from inputFormat: AudioStreamBasicDescription) -> AudioStreamBasicDescription {
        return AudioStreamBasicDescription(
            mSampleRate: inputFormat.mSampleRate,
            mFormatID: kAudioFormatMPEG4AAC,
            mFormatFlags: 0,
            mBytesPerPacket: 0,
            mFramesPerPacket: 1024,
            mBytesPerFrame: 0,
            mChannelsPerFrame: inputFormat.mChannelsPerFrame,
            mBitsPerChannel: 0,
            mReserved: 0
        )
    }

    private func configureConverter(
        converter: AudioConverterRef,
        destinationFormat: inout AudioStreamBasicDescription
    ) throws {
        var outputBitRate: UInt32 = 64000
        if destinationFormat.mSampleRate >= 44100 {
            outputBitRate = 192000
        } else if destinationFormat.mSampleRate < 22000 {
            outputBitRate = 32000
        }

        let propSize = UInt32(MemoryLayout.size(ofValue: outputBitRate))
        let status = AudioConverterSetProperty(
            converter,
            kAudioConverterEncodeBitRate,
            propSize,
            &outputBitRate
        )

        if status != noErr {
            Logger.encoder.warning("Failed to set bitrate: \(status)")
        }
    }

    private func getConverterFormats(
        converter: AudioConverterRef,
        inputFormat: AudioStreamBasicDescription
    ) throws -> (input: AudioStreamBasicDescription, output: AudioStreamBasicDescription) {
        var inputFormatVar = inputFormat
        var outputFormatVar = AudioStreamBasicDescription()

        var size = UInt32(MemoryLayout.stride(ofValue: inputFormatVar))
        var status = AudioConverterGetProperty(
            converter,
            kAudioConverterCurrentInputStreamDescription,
            &size,
            &inputFormatVar
        )

        guard status == noErr else {
            AudioConverterDispose(converter)
            Logger.encoder.error(
                "AudioConverterGetProperty kAudioConverterCurrentInputStreamDescription fail: \(status)"
            )
            throw NSError(
                domain: "AACEncoder",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Failed to get input format"]
            )
        }

        size = UInt32(MemoryLayout.stride(ofValue: outputFormatVar))
        status = AudioConverterGetProperty(
            converter,
            kAudioConverterCurrentOutputStreamDescription,
            &size,
            &outputFormatVar
        )

        guard status == noErr else {
            AudioConverterDispose(converter)
            Logger.encoder.error(
                "AudioConverterGetProperty kAudioConverterCurrentOutputStreamDescription failed: \(status)"
            )
            throw NSError(
                domain: "AACEncoder",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Failed to get output format"]
            )
        }

        return (inputFormatVar, outputFormatVar)
    }
}

// MARK: - Frame Encoding

extension AACEncoder {
    private func encodeNextPacket(
        converter: AudioConverterRef,
        inputFormat: AudioStreamBasicDescription,
        bytesPerFrame: Int,
        timestamp: CMTime
    ) async -> AudioData? {
        let aacFramesPerPacket = 1024
        let framesToEncode = aacFramesPerPacket
        let bytesToEncode = framesToEncode * bytesPerFrame

        let framesToEncodeData = frameBuffer.prefix(bytesToEncode)
        let pcmBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bytesToEncode)
        framesToEncodeData.copyBytes(to: pcmBuffer, count: bytesToEncode)

        frameBuffer.removeFirst(bytesToEncode)
        framesInBuffer -= framesToEncode

        let bufferList = createAudioBufferList(
            pcmBuffer: pcmBuffer,
            bytesToEncode: bytesToEncode,
            channels: inputFormat.mChannelsPerFrame
        )

        let result = await convertAudio(
            converter: converter,
            inputBufferList: bufferList,
            inputFormat: inputFormat,
            timestamp: timestamp
        )

        pcmBuffer.deallocate()
        bufferList.deallocate()
        return result
    }

    private func createAudioBufferList(
        pcmBuffer: UnsafeMutablePointer<UInt8>,
        bytesToEncode: Int,
        channels: UInt32
    ) -> UnsafeMutablePointer<AudioBufferList> {
        let bufferList = UnsafeMutablePointer<AudioBufferList>.allocate(capacity: 1)
        let srcBufferList = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
                mNumberChannels: channels,
                mDataByteSize: UInt32(bytesToEncode),
                mData: UnsafeMutableRawPointer(pcmBuffer)
            )
        )
        bufferList.initialize(to: srcBufferList)
        return bufferList
    }

    private func convertAudio(
        converter: AudioConverterRef,
        inputBufferList: UnsafeMutablePointer<AudioBufferList>,
        inputFormat: AudioStreamBasicDescription,
        timestamp: CMTime
    ) async -> AudioData? {
        guard let outputFormat else {
            return nil
        }

        guard let conversionSetup = prepareConversion(
            converter: converter,
            outputFormat: outputFormat,
            inputBufferList: inputBufferList,
            inputFormat: inputFormat
        ) else {
            return nil
        }
        defer {
            conversionSetup.outputBuffer.deallocate()
            conversionSetup.outputPacketDescs.deinitialize(count: conversionSetup.maxPackets)
            conversionSetup.outputPacketDescs.deallocate()
            conversionSetup.callbackStatePtr.deinitialize(count: 1)
            conversionSetup.callbackStatePtr.deallocate()
        }

        guard let result = performAudioConversion(
            converter: converter,
            setup: conversionSetup
        ) else {
            return nil
        }

        let aacData = AACData(
            outputBuffer: conversionSetup.outputBuffer,
            outputPacketDescs: conversionSetup.outputPacketDescs,
            packetCount: result.packetCount,
            bufferSize: conversionSetup.bufferSize,
            outputFormat: outputFormat,
            timestamp: timestamp
        )

        return extractEncodedData(aacData: aacData)
    }

    private struct ConversionSetup {
        let outputBuffer: UnsafeMutablePointer<UInt8>
        let outputPacketDescs: UnsafeMutablePointer<AudioStreamPacketDescription>
        let maxPackets: Int
        let bufferSize: Int
        let callbackStatePtr: UnsafeMutablePointer<CallbackState>
        let callback: AudioConverterComplexInputDataProc
    }

    private struct ConversionResult {
        let packetCount: Int
    }

    struct AACData {
        let outputBuffer: UnsafeMutablePointer<UInt8>
        let outputPacketDescs: UnsafeMutablePointer<AudioStreamPacketDescription>
        let packetCount: Int
        let bufferSize: Int
        let outputFormat: AudioStreamBasicDescription
        let timestamp: CMTime
    }

    private func prepareConversion(
        converter: AudioConverterRef,
        outputFormat: AudioStreamBasicDescription,
        inputBufferList: UnsafeMutablePointer<AudioBufferList>,
        inputFormat: AudioStreamBasicDescription
    ) -> ConversionSetup? {
        guard let outputSizePerPacket = getOutputPacketSize(
            converter: converter,
            outputFormat: outputFormat
        ) else {
            return nil
        }

        let theOutputBufferSize: UInt32 = 32768
        let ioOutputDataPackets: UInt32 = theOutputBufferSize / outputSizePerPacket

        let outputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: Int(theOutputBufferSize))
        outputBuffer.initialize(repeating: 0, count: Int(theOutputBufferSize))

        let maxPackets = Int(ioOutputDataPackets)
        let outputPacketDescs = UnsafeMutablePointer<AudioStreamPacketDescription>.allocate(capacity: maxPackets)
        outputPacketDescs.initialize(repeating: AudioStreamPacketDescription(), count: maxPackets)

        guard inputBufferList.pointee.mNumberBuffers > 0,
              inputBufferList.pointee.mBuffers.mDataByteSize > 0,
              inputBufferList.pointee.mBuffers.mData != nil else {
            Logger.encoder.error("Invalid input buffer list")
            outputBuffer.deallocate()
            outputPacketDescs.deallocate()
            return nil
        }

        let bytesPerPacket = inputFormat.mBytesPerPacket > 0 ? inputFormat.mBytesPerPacket : inputFormat.mBytesPerFrame
        guard bytesPerPacket > 0 else {
            Logger.encoder.error("Invalid bytesPerPacket: \(bytesPerPacket)")
            outputBuffer.deallocate()
            outputPacketDescs.deallocate()
            return nil
        }

        let inputBytes = Int(inputBufferList.pointee.mBuffers.mDataByteSize)
        let inputFrames = inputBytes / Int(bytesPerPacket)
        let totalPackets = UInt32(inputFrames)

        let (callback, callbackStatePtr) = makeConverterCallback(
            inputBufferList: inputBufferList,
            totalPackets: totalPackets
        )

        return ConversionSetup(
            outputBuffer: outputBuffer,
            outputPacketDescs: outputPacketDescs,
            maxPackets: maxPackets,
            bufferSize: Int(theOutputBufferSize),
            callbackStatePtr: callbackStatePtr,
            callback: callback
        )
    }

    private func performAudioConversion(
        converter: AudioConverterRef,
        setup: ConversionSetup
    ) -> ConversionResult? {
        var destBufferList = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
                mNumberChannels: 0, // Will be set by converter
                mDataByteSize: UInt32(setup.bufferSize),
                mData: UnsafeMutableRawPointer(setup.outputBuffer)
            )
        )

        var ioOutputDataPackets = UInt32(setup.maxPackets)

        let status = AudioConverterFillComplexBuffer(
            converter,
            setup.callback,
            UnsafeMutableRawPointer(setup.callbackStatePtr),
            &ioOutputDataPackets,
            &destBufferList,
            setup.outputPacketDescs
        )

        guard status == noErr || status == 1, ioOutputDataPackets > 0 else {
            Logger.encoder.error(
                "AudioConverterFillComplexBuffer failed: status=\(status), packets=\(ioOutputDataPackets)"
            )
            return nil
        }

        return ConversionResult(packetCount: Int(ioOutputDataPackets))
    }

    struct CallbackState {
        let bufferList: UnsafeMutablePointer<AudioBufferList>
        let totalPackets: UInt32
        var hasProvidedData: Bool = false
    }

    private func makeConverterCallback(
        inputBufferList: UnsafeMutablePointer<AudioBufferList>,
        totalPackets: UInt32
    ) -> (AudioConverterComplexInputDataProc, UnsafeMutablePointer<CallbackState>) {
        let callbackStatePtr = UnsafeMutablePointer<CallbackState>.allocate(capacity: 1)
        callbackStatePtr.initialize(to: CallbackState(
            bufferList: inputBufferList,
            totalPackets: totalPackets
        ))

        let callback: AudioConverterComplexInputDataProc =
        { (_, ioNumberDataPackets, ioData, _, userData) -> OSStatus in
            guard let userData = userData else {
                return -50
            }
            let statePtr = userData.assumingMemoryBound(to: CallbackState.self)

            if statePtr.pointee.hasProvidedData {
                ioNumberDataPackets.pointee = 0
                return 1
            }

            ioData.pointee = statePtr.pointee.bufferList.pointee
            ioNumberDataPackets.pointee = statePtr.pointee.totalPackets
            statePtr.pointee.hasProvidedData = true

            return noErr
        }

        return (callback, callbackStatePtr)
    }

    private func extractEncodedData(
        aacData: AACData
    ) -> AudioData? {
        var encodedData = Data()

        for packetIndex in 0..<aacData.packetCount {
            let packetDesc = aacData.outputPacketDescs[packetIndex]
            let packetStart = Int(packetDesc.mStartOffset)
            let packetSize = Int(packetDesc.mDataByteSize)
            let packetEnd = packetStart + packetSize

            guard packetEnd <= aacData.bufferSize else {
                Logger.encoder.error("Packet \(packetIndex) extends beyond buffer")
                continue
            }

            // Skip runt packets — valid AAC frames are larger than this
            if packetSize < 50 {
                continue
            }

            let packetData = Data(
                bytes: aacData.outputBuffer.advanced(by: packetStart),
                count: packetSize
            )

            let adtsHeader = createADTSHeader(
                aacDataLength: packetSize,
                sampleRate: aacData.outputFormat.mSampleRate,
                channelCount: aacData.outputFormat.mChannelsPerFrame
            )

            encodedData.append(adtsHeader)
            encodedData.append(packetData)
        }

        guard !encodedData.isEmpty else {
            return nil
        }

        return AudioData(
            data: encodedData,
            timestamp: aacData.timestamp
        )
    }

    private func getOutputPacketSize(
        converter: AudioConverterRef,
        outputFormat: AudioStreamBasicDescription
    ) -> UInt32? {
        var outputSizePerPacket = outputFormat.mBytesPerPacket
        if outputSizePerPacket == 0 {
            var size = UInt32(MemoryLayout.size(ofValue: outputSizePerPacket))
            let status = AudioConverterGetProperty(
                converter,
                kAudioConverterPropertyMaximumOutputPacketSize,
                &size,
                &outputSizePerPacket
            )

            guard status == noErr else {
                Logger.encoder.error("AudioConverterGetProperty failed: \(status)")
                return nil
            }
        }
        return outputSizePerPacket
    }
}

// MARK: - ADTS Header Creation

extension AACEncoder {
    private func createADTSHeader(
        aacDataLength: Int,
        sampleRate: Double,
        channelCount: UInt32
    ) -> Data {
        let sampleRateIndex = getSampleRateIndex(from: sampleRate)
        let frameLength = UInt16(7 + aacDataLength)

        var header = Data(count: 7)
        let profile: UInt8 = 2

        header[0] = 0xFF
        header[1] = 0xF1

        let profileBits = (profile - 1) << 6
        let sampleRateBits = (sampleRateIndex & 0x0F) << 2
        let channelBits = (UInt8(channelCount) & 0x07) >> 2
        header[2] = profileBits | sampleRateBits | channelBits

        let channelConfigHigh = (UInt8(channelCount) & 0x03) << 6
        let frameLengthHigh = UInt8((frameLength >> 11) & 0x03)
        header[3] = channelConfigHigh | frameLengthHigh

        header[4] = UInt8((frameLength >> 3) & 0xFF)

        let frameLengthLow = UInt8((frameLength & 0x07) << 5)
        header[5] = frameLengthLow | 0x1F

        header[6] = 0xFC

        return header
    }

    private func getSampleRateIndex(from sampleRate: Double) -> UInt8 {
        switch Int(sampleRate) {
        case 96000: return 0
        case 88200: return 1
        case 64000: return 2
        case 48000: return 3
        case 44100: return 4
        case 32000: return 5
        case 24000: return 6
        case 22050: return 7
        default: return 4
        }
    }
}
