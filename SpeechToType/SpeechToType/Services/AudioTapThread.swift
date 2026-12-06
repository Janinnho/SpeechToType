//
//  AudioTapThread.swift
//  SpeechToType
//
//  AVAudioEngine.stop() waits until the in-flight tap callback returns. Calling it
//  from that callback deadlocks the engine (and, on the main thread, the app).
//

import Foundation

nonisolated enum AudioTapThread {
    private static let key = "SpeechToType.AudioTapThread"

    static func begin() {
        Thread.current.threadDictionary[key] = true
    }

    static func end() {
        Thread.current.threadDictionary[key] = false
    }

    static var isCurrent: Bool {
        Thread.current.threadDictionary[key] as? Bool == true
    }
}
