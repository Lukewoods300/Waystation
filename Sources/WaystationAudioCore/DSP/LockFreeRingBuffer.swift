import Foundation

/// Pre-allocated lock-free ring buffer for streaming stereo samples from the real-time audio thread
/// to the UI analysis thread without locks or memory allocations.
public final class StereoAnalysisRingBuffer {
    private let capacity: Int
    private let leftBuffer: UnsafeMutablePointer<Float>
    private let rightBuffer: UnsafeMutablePointer<Float>
    private var writeIndex: Int = 0
    private var readIndex: Int = 0

    public init(capacity: Int = 16384) {
        self.capacity = max(1024, capacity)
        self.leftBuffer = .allocate(capacity: self.capacity)
        self.rightBuffer = .allocate(capacity: self.capacity)
        self.leftBuffer.initialize(repeating: 0, count: self.capacity)
        self.rightBuffer.initialize(repeating: 0, count: self.capacity)
    }

    deinit {
        leftBuffer.deallocate()
        rightBuffer.deallocate()
    }

    /// Called once per render buffer from the real-time audio thread (1 memory barrier per block).
    @inline(__always)
    public func pushBlock(left: UnsafePointer<Float>, right: UnsafePointer<Float>, count: Int) {
        guard count > 0 else { return }
        var w = writeIndex
        let cap = capacity
        if count >= cap {
            let start = count - cap
            leftBuffer.update(from: left + start, count: cap)
            rightBuffer.update(from: right + start, count: cap)
            w = 0
        } else {
            let firstPart = min(count, cap - w)
            (leftBuffer + w).update(from: left, count: firstPart)
            (rightBuffer + w).update(from: right, count: firstPart)
            let remaining = count - firstPart
            if remaining > 0 {
                leftBuffer.update(from: left + firstPart, count: remaining)
                rightBuffer.update(from: right + firstPart, count: remaining)
            }
            w = (w + count) % cap
        }
        OSMemoryBarrier()
        writeIndex = w
    }

    /// Called from the analysis/UI thread to copy up to `count` recent frames.
    public func readLatest(intoLeft: inout [Float], intoRight: inout [Float], maxFrames: Int) -> Int {
        OSMemoryBarrier()
        let w = writeIndex
        let r = readIndex
        let available = (w - r + capacity) % capacity
        let toRead = min(available, maxFrames)
        guard toRead > 0 else { return 0 }

        if intoLeft.count < toRead { intoLeft = [Float](repeating: 0, count: toRead) }
        if intoRight.count < toRead { intoRight = [Float](repeating: 0, count: toRead) }

        var idx = (w - toRead + capacity) % capacity
        for i in 0..<toRead {
            intoLeft[i] = leftBuffer[idx]
            intoRight[i] = rightBuffer[idx]
            idx = (idx + 1) % capacity
        }
        readIndex = w
        return toRead
    }
}

/// Pre-decoded stereo PCM buffer held in memory for zero-allocation looping in the render callback.
public final class PreloadedAudioBuffer {
    public let id: UUID
    public let leftSamples: [Float]
    public let rightSamples: [Float]
    public let sampleRate: Double
    public let frameCount: Int

    public init(id: UUID, leftSamples: [Float], rightSamples: [Float], sampleRate: Double) {
        self.id = id
        self.leftSamples = leftSamples
        self.rightSamples = rightSamples
        self.sampleRate = sampleRate
        self.frameCount = min(leftSamples.count, rightSamples.count)
    }
}
