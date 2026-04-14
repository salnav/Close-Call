//
//  MediaSynchronizer.swift
//  Close Call
//
//  Created by Salman Navroz on 12/29/25.
//

import AVFoundation
import AVKit
import OSLog

class MediaSynchronizer {
    // MARK: - Properties

    private let queue = DispatchQueue(label: "com.closecall.sync", qos: .userInteractive)
    private let synchronizer = AVSampleBufferRenderSynchronizer()
    private var audioRenderer = AVSampleBufferAudioRenderer()

    private var anchorRTP: CMTime?
    private var anchorSyncTime: CMTime?
    private let bufferDelay = CMTime(value: 50, timescale: 1000)

    private var lastAudioRTP: CMTime?
    private var nextAudioSampleTime: CMTime = .invalid
}

// MARK: - Public API

extension MediaSynchronizer: MediaSynchronizing {
    func addRenderer(_ layer: AVSampleBufferDisplayLayer) {
        queue.async { [weak self] in
            guard let self else { return }
            synchronizer.addRenderer(layer)
        }
    }

    func addAudioRenderer() {
        queue.async { [weak self] in
            guard let self else { return }
            synchronizer.addRenderer(audioRenderer)
        }
    }

    func enqueueAudio(_ sample: CMSampleBuffer, rtpTimestamp: CMTime) {
        queue.async { [weak self] in
            guard let self else { return }
            if audioNeedsReset() {
                let newRenderer = AVSampleBufferAudioRenderer()
                synchronizer.addRenderer(newRenderer)
                audioRenderer = newRenderer

                anchorRTP = nil
                anchorSyncTime = nil
                nextAudioSampleTime = .invalid
                lastAudioRTP = nil
            }

            if let lastRTP = lastAudioRTP, CMTimeCompare(lastRTP, rtpTimestamp) == 0 {
                return
            }
            lastAudioRTP = rtpTimestamp

            if anchorRTP == nil {
                setAnchor(rtp: rtpTimestamp)
            }

            var pts = rtpToSyncTime(rtp: rtpTimestamp)

            if nextAudioSampleTime.isValid && CMTimeCompare(pts, nextAudioSampleTime) < 0 {
                pts = nextAudioSampleTime
            }

            guard let retimed = retimeSample(sample, to: pts, isAudio: true) else {
                return
            }

            let finalDuration = CMSampleBufferGetDuration(retimed)
            nextAudioSampleTime = CMTimeAdd(pts, finalDuration)

            guard audioRenderer.isReadyForMoreMediaData else {
                return
            }
            audioRenderer.enqueue(retimed)
        }
    }

    func enqueueVideo(_ pixelBuffer: CVPixelBuffer, rtpTimestamp: CMTime, to layer: AVSampleBufferDisplayLayer) {
        queue.async { [weak self] in
            guard let self else { return }
            guard anchorRTP != nil else { return }

            guard let sample = createVideoSample(from: pixelBuffer) else { return }
            let syncTime = rtpToSyncTime(rtp: rtpTimestamp)
            guard let retimed = retimeSample(sample, to: syncTime, isAudio: false) else { return }
            guard layer.sampleBufferRenderer.isReadyForMoreMediaData else { return }

            layer.sampleBufferRenderer.enqueue(retimed)
        }
    }
}

// MARK: - Timing

extension MediaSynchronizer {
    private func setAnchor(rtp: CMTime) {
        let now = CMClockGetTime(CMClockGetHostTimeClock())

        let firstSyncTime = CMTimeAdd(now, bufferDelay)

        self.anchorRTP = rtp
        self.anchorSyncTime = firstSyncTime
        self.nextAudioSampleTime = .invalid

        synchronizer.setRate(1.0, time: firstSyncTime)
    }

    private func rtpToSyncTime(rtp: CMTime) -> CMTime {
        guard let anchorRTP, let anchorSyncTime else {
            let now = CMClockGetTime(CMClockGetHostTimeClock())
            return CMTimeAdd(now, bufferDelay)
        }

        let rtpOffset = CMTimeSubtract(rtp, anchorRTP)

        let syncTime = CMTimeAdd(anchorSyncTime, rtpOffset)

        let currentSyncTime = synchronizer.currentTime()
        let minSyncTime = CMTimeAdd(currentSyncTime, bufferDelay)

        if CMTimeCompare(syncTime, minSyncTime) < 0 {
            return minSyncTime
        }
        return syncTime
    }

    private func retimeSample(_ sample: CMSampleBuffer, to pts: CMTime, isAudio: Bool) -> CMSampleBuffer? {
        var duration = CMSampleBufferGetDuration(sample)
        if isAudio {
            let numSamples = CMSampleBufferGetNumSamples(sample)
            if numSamples > 1 {
                duration = CMTimeMultiplyByRatio(duration, multiplier: 1, divisor: Int32(numSamples))
            }
        }

        var timing = CMSampleTimingInfo(
            duration: duration,
            presentationTimeStamp: pts,
            decodeTimeStamp: .invalid
        )

        var newSample: CMSampleBuffer?
        let status = CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: sample,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleBufferOut: &newSample
        )

        if status != noErr {
            Logger.sync.error("Retime failed: \(status)")
            return nil
        }

        return newSample
    }

    private func audioNeedsReset() -> Bool {
        guard audioRenderer.status != .failed else { return true }
        guard nextAudioSampleTime.isValid else { return false }
        let currentTime = synchronizer.currentTime()
        /// Reset audio if playback has drifted more than 100ms behind expected sample time
        let drift = CMTimeGetSeconds(CMTimeSubtract(currentTime, nextAudioSampleTime))
        if drift > 0.1 {
            return true
        }
        return false
    }
}

// MARK: - Video Sample Creation

extension MediaSynchronizer {
    private func createVideoSample(from pixelBuffer: CVPixelBuffer) -> CMSampleBuffer? {
        var format: CMFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescriptionOut: &format
        )
        guard let formatDesc = format else { return nil }

        var sample: CMSampleBuffer?
        var dummyTiming = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: .zero,
            decodeTimeStamp: .invalid
        )

        CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDesc,
            sampleTiming: &dummyTiming,
            sampleBufferOut: &sample
        )

        return sample
    }
}
