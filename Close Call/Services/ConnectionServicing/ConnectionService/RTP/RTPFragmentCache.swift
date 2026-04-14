//
//  RTPFragmentCache.swift
//  Close Call
//
//  Created by Salman Navroz on 12/1/25.
//

import AVKit

struct StartFragmentMetadata {
    let baseSeq: UInt16
    let nalHeader: UInt8
    let timestamp: UInt32
    let chunkData: Data
    let isEnd: Bool
    let orientation: UIDeviceOrientation
}

struct ReassembledFragment {
    let nalData: Data
    let timestamp: UInt32
    let orientation: UIDeviceOrientation
}

struct FragmentCache {
    var fragments: [UInt16: Data] = [:]
    let nalHeader: UInt8
    let timestamp: UInt32
    var hasEnd: Bool = false
    let orientation: UIDeviceOrientation

    mutating func addFragment(sequenceNumber: UInt16, chunkData: Data, isEnd: Bool) {
        fragments[sequenceNumber] = chunkData
        if isEnd {
            hasEnd = true
        }
    }

    func reassemble() -> Data? {
        guard hasEnd else { return nil }

        let sortedSeqs = fragments.keys.sorted()
        guard let startSeq = sortedSeqs.first else { return nil }
        guard let endSeq = sortedSeqs.last else { return nil }

        let expectedCount: Int
        if endSeq >= startSeq {
            expectedCount = Int(endSeq - startSeq) + 1
        } else {
            expectedCount = Int(UInt16.max - startSeq + endSeq + 1) + 1
        }

        if fragments.count != expectedCount {
            return nil
        }

        var currentSeq = startSeq
        let sortedSeqsSet = Set(sortedSeqs)
        for _ in 0..<expectedCount {
            if !sortedSeqsSet.contains(currentSeq) {
                return nil
            }
            currentSeq = currentSeq &+ 1
            if currentSeq == 0 {
                break
            }
        }

        var nalUnit = Data()
        nalUnit.append(nalHeader)

        for seq in sortedSeqs {
            guard let chunk = fragments[seq] else {
                return nil
            }
            nalUnit.append(chunk)
        }

        return nalUnit
    }
}

actor RTPFragmentCache {
    /// Max sequence number gap between a fragment and its base to be considered part of the same NAL unit
    private let maxFragmentSpan = 256

    private var fragmentCache: [UInt16: FragmentCache] = [:]

    func addStartFragment(_ metadata: StartFragmentMetadata) {
        let cache = FragmentCache(
            fragments: [metadata.baseSeq: metadata.chunkData],
            nalHeader: metadata.nalHeader,
            timestamp: metadata.timestamp,
            hasEnd: metadata.isEnd,
            orientation: metadata.orientation
        )
        fragmentCache[metadata.baseSeq] = cache
    }

    func addFragment(baseSeq: UInt16, sequenceNumber: UInt16, chunkData: Data, isEnd: Bool) {
        fragmentCache[baseSeq]?.addFragment(sequenceNumber: sequenceNumber, chunkData: chunkData, isEnd: isEnd)
    }

    func findBaseSequenceNumber(for sequenceNumber: UInt16, timestamp: UInt32) -> UInt16? {
        for (baseSeq, cache) in fragmentCache where cache.timestamp == timestamp {
            if sequenceNumber >= baseSeq {
                let diff = Int(sequenceNumber - baseSeq)
                if diff < maxFragmentSpan {
                    return baseSeq
                }
            } else {
                let diff = Int(UInt16.max - baseSeq + sequenceNumber + 1)
                if diff < maxFragmentSpan {
                    return baseSeq
                }
            }
        }
        return nil
    }

    func checkAndReassemble(baseSeq: UInt16) -> ReassembledFragment? {
        guard let cache = fragmentCache[baseSeq] else { return nil }

        if let completeNAL = cache.reassemble() {
            fragmentCache.removeValue(forKey: baseSeq)
            return ReassembledFragment(
                nalData: completeNAL,
                timestamp: cache.timestamp,
                orientation: cache.orientation
            )
        } else {
            fragmentCache.removeValue(forKey: baseSeq)
            return nil
        }
    }
}
