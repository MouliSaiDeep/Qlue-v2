package com.qlue.sloths1

import org.junit.Assert.*
import org.junit.Test

class SpeechNoiseGateTest {
    @Test fun `stationary noise is silenced without changing samples or offsets`() {
        val gate = SpeechNoiseGate { false }
        val frames = mutableListOf<Pair<ByteArray, Long>>()
        val emit: (ByteArray, Long, Boolean, Int) -> Unit = { bytes, offset, speech, suppressed ->
            frames.add(bytes to offset); assertFalse(speech); assertEquals(bytes.size / 2, suppressed)
        }
        repeat(8) { gate.append(ByteArray(2560) { 27 }, it * 1280L, emit) }
        gate.append(ByteArray(320) { 27 }, 10240L, emit)
        gate.finish(emit)
        assertEquals((0L..7L).map { it * 1280 } + 10240, frames.map { it.second })
        assertEquals(20800, frames.sumOf { it.first.size })
        assertTrue(frames.all { f -> f.first.all { it == 0.toByte() } })
    }

    @Test fun `pre roll and consonant tail retained then background noise gated`() {
        var inputFrame = 0
        var subFrame = 0
        val gate = SpeechNoiseGate {
            val active = inputFrame in 3..5
            if (++subFrame == 4) { subFrame = 0; inputFrame++ }
            active
        }
        val kept = mutableListOf<Boolean>(); val activity = mutableListOf<Boolean>()
        val emit: (ByteArray, Long, Boolean, Int) -> Unit = { bytes, _, speech, _ ->
            kept.add(bytes[0] != 0.toByte()); activity.add(speech)
        }
        repeat(12) { gate.append(ByteArray(2560) { 1 }, it * 1280L, emit) }
        gate.finish(emit)
        assertEquals((0..11).map { it in 1..8 }, kept)
        assertEquals((0..11).map { it in 3..5 }, activity)
    }

    @Test fun `isolated transient does not become speech`() {
        var call = 0
        val gate = SpeechNoiseGate { ++call == 5 }
        val activity = mutableListOf<Boolean>()
        val emit: (ByteArray, Long, Boolean, Int) -> Unit = { _, _, speech, _ -> activity.add(speech) }
        repeat(5) { gate.append(ByteArray(2560), it * 1280L, emit) }; gate.finish(emit)
        assertTrue(activity.none { it })
    }

    private fun pcmChunk(amplitude: Int): ByteArray {
        val lo = (amplitude and 0xff).toByte()
        val hi = ((amplitude ushr 8) and 0xff).toByte()
        return ByteArray(2560) { i -> if (i % 2 == 0) lo else hi }
    }

    @Test fun `brief noise bursts shorter than onset duration are suppressed`() {
        var chunk = 0
        val gate = SpeechNoiseGate(
            classify = { chunk in 2..3 },
            minSpeechRms = 0.012,
            noiseMultiplier = 2.2,
            speakerFloorRatio = 0.22,
            maxSpeakerFloor = 0.035,
            onsetChunks = 3,
        )
        val emitted = mutableListOf<Pair<ByteArray, Boolean>>()
        for (i in 0 until 8) {
            chunk = i
            val bytes = if (i in 2..3) pcmChunk(4000) else pcmChunk(100)
            gate.append(bytes, i * 1280L) { b, _, speech, _ -> emitted.add(b to speech) }
        }
        gate.finish { b, _, speech, _ -> emitted.add(b to speech) }
        assertTrue(emitted.none { it.second })
        assertTrue(emitted.all { (b, _) -> b.all { it == 0.toByte() } })
    }

    @Test fun `crowded ambient noise floor rejects far field chatter while near field voice passes`() {
        var chunk = 0
        val gate = SpeechNoiseGate(
            classify = { chunk >= 10 },
            minSpeechRms = 0.012,
            noiseMultiplier = 2.2,
            speakerFloorRatio = 0.22,
            maxSpeakerFloor = 0.035,
            onsetChunks = 3,
        )
        val activity = mutableListOf<Boolean>()
        val kept = mutableListOf<Boolean>()
        for (i in 0 until 20) {
            chunk = i
            // 0..9: ambient crowd (RMS ~0.024)
            // 10..13: far-field chatter triggering VAD (RMS ~0.039 < 0.024*2.2)
            // 14..18: candidate speaking into mic (RMS ~0.122)
            // 19: silence
            val amp = when (i) {
                in 0..9 -> 800
                in 10..13 -> 1300
                in 14..18 -> 4000
                else -> 800
            }
            gate.append(pcmChunk(amp), i * 1280L) { b, _, speech, _ ->
                activity.add(speech)
                kept.add(b.any { it != 0.toByte() })
            }
        }
        gate.finish { b, _, speech, _ ->
            activity.add(speech)
            kept.add(b.any { it != 0.toByte() })
        }
        assertTrue(activity.subList(0, 16).none { it })
        assertTrue(activity[16] && activity[17] && activity[18])
        assertTrue(kept[14]) // 160ms pre-roll retained before speech confirmation at 16
        assertFalse(kept[10]) // far-field chatter zero-filled
    }

    @Test fun `post answer chatter below speaker floor is gated out`() {
        var chunk = 0
        val gate = SpeechNoiseGate(
            classify = { chunk in 2..6 || chunk in 10..15 },
            minSpeechRms = 0.012,
            noiseMultiplier = 2.2,
            speakerFloorRatio = 0.22,
            maxSpeakerFloor = 0.035,
            onsetChunks = 3,
        )
        val activity = mutableListOf<Boolean>()
        for (i in 0 until 18) {
            chunk = i
            val amp = when (i) {
                in 2..6 -> 5000 // ~0.15 RMS speaker voice -> floor ~0.033
                in 10..15 -> 900 // ~0.027 RMS crowd chatter
                else -> 100
            }
            gate.append(pcmChunk(amp), i * 1280L) { _, _, speech, _ -> activity.add(speech) }
        }
        gate.finish { _, _, speech, _ -> activity.add(speech) }
        assertTrue(activity.subList(4, 7).all { it })
        assertTrue(activity.subList(10, 18).none { it })
    }

    @Test fun `onset pre-roll and tail hangover preserve word starts and brief mid-sentence pauses`() {
        var chunk = 0
        // Speech chunks 3..6, brief 6-chunk pause (7..12, 480ms), resumed speech 13..15
        val gate = SpeechNoiseGate(
            classify = { chunk in 3..6 || chunk in 13..15 },
            minSpeechRms = 0.008,
            noiseMultiplier = 2.0,
            speakerFloorRatio = 0.14,
            maxSpeakerFloor = 0.022,
            onsetChunks = 3,
            tailChunks = 10,
        )
        val activity = mutableListOf<Boolean>()
        val kept = mutableListOf<Boolean>()
        for (i in 0 until 20) {
            chunk = i
            val amp = when {
                i in 3..6 || i in 13..15 -> 3000
                i in 7..12 -> 350 // brief soft breath / word gap
                else -> 100
            }
            gate.append(pcmChunk(amp), i * 1280L) { b, _, speech, _ ->
                activity.add(speech)
                kept.add(b.any { it != 0.toByte() })
            }
        }
        gate.finish { b, _, speech, _ ->
            activity.add(speech)
            kept.add(b.any { it != 0.toByte() })
        }
        // Onset chunks 3..5 plus pre-roll kept without clipping the first syllable
        assertTrue(kept[3] && kept[4] && kept[5])
        // Mid-sentence pause 7..12 stays audio-intact (no zero-fill breakup) while speech=false
        assertTrue(activity.subList(7, 13).none { it })
        assertTrue(kept.subList(7, 13).all { it })
        // After a brief pause once speaker has spoken, a single voiced chunk (chunk 13) re-asserts speech=true immediately
        assertTrue(activity[13])
    }

    @Test
    fun `soft conversational speech does not push noise floor up to silence resumed phrases`() {
        var vadActive = false
        val gate = SpeechNoiseGate(
            classify = { vadActive },
            minSpeechRms = 0.006,
            noiseMultiplier = 2.0,
            speakerFloorRatio = 0.10,
            maxSpeakerFloor = 0.016,
            onsetChunks = 3,
            tailChunks = 12,
        )
        val activity = mutableListOf<Boolean>()
        // Seed quiet room floor (~150 amp), speak clearly (3500 amp), drop briefly to soft unvoiced consonants (1100 amp, vad=false), resume at soft speech (1600 amp, vad=true)
        for (i in 0 until 15) {
            vadActive = i in 2..5 || i in 12..14
            val amp = when {
                i in 2..5 -> 3500
                i in 6..11 -> 1100
                i in 12..14 -> 1600
                else -> 150
            }
            gate.append(pcmChunk(amp), i * 1280L) { _, _, speech, _ -> activity.add(speech) }
        }
        gate.finish { _, _, speech, _ -> activity.add(speech) }
        assertTrue(activity.subList(12, 15).all { it })
    }
}
