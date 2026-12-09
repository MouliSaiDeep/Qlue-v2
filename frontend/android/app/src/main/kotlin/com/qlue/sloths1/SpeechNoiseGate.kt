package com.qlue.sloths1

import kotlin.math.sqrt

/** Local VAD gating, with 160ms pre-roll and 240ms tail to retain word edges.
 * Non-speech is zero-filled, never removed: sample offsets and timing survive.
 * The classifier consumes 20ms of PCM16 mono at 16kHz on the audio thread.
 */
class SpeechNoiseGate(
    private val minSpeechRms: Double = 0.0,
    private val noiseMultiplier: Double = 0.0,
    private val speakerFloorRatio: Double = 0.0,
    private val maxSpeakerFloor: Double = 0.035,
    private val onsetChunks: Int = 1,
    private val tailChunks: Int = 3,
    private val classify: (ShortArray) -> Boolean,
) {
    private data class Frame(val pcm: ByteArray, val offset: Long, val speech: Boolean, var keep: Boolean)
    private val pending = java.util.ArrayDeque<Frame>()
    private val preRollLimit = maxOf(2, onsetChunks)
    private var tail = 0
    private var noiseFloorRms = 0.0
    private var noiseSeeded = false
    private var speakerRms = 0.0
    private var consecutiveSpeech = 0

    fun append(pcm: ByteArray, offset: Long, emit: (ByteArray, Long, Boolean, Int) -> Unit) {
        require(pcm.isNotEmpty() && pcm.size <= 2560 && pcm.size % 2 == 0)
        var positive = 0
        var frames = 0
        var power = 0.0
        var totalSamples = 0
        for (start in pcm.indices step 640) {
            val count = minOf(320, (pcm.size - start) / 2)
            val samples = ShortArray(320)
            for (i in 0 until count) {
                val sample = ((pcm[start + i * 2].toInt() and 255) or
                    (pcm[start + i * 2 + 1].toInt() shl 8)).toShort()
                samples[i] = sample
                val d = sample.toDouble()
                power += d * d
            }
            totalSamples += count
            if (classify(samples)) positive++
            frames++
        }
        val rms = if (totalSamples > 0) sqrt(power / totalSamples) / 32768.0 else 0.0
        // Isolated 20ms clicks must not extend the four-second answer boundary.
        val vadSpeech = positive >= minOf(2, frames)
        if (noiseMultiplier > 0.0) {
            if (!noiseSeeded) {
                noiseFloorRms = if (vadSpeech) {
                    minOf(rms, 0.015).coerceAtLeast(0.002)
                } else {
                    rms.coerceIn(0.002, 0.06)
                }
                noiseSeeded = true
            } else if (rms < noiseFloorRms) {
                noiseFloorRms = noiseFloorRms * 0.80 + rms * 0.20
            } else if (!vadSpeech && rms <= noiseFloorRms * 1.8 && (speakerRms == 0.0 || rms < speakerRms * 0.30)) {
                noiseFloorRms = (noiseFloorRms * 0.94 + rms * 0.06).coerceAtMost(0.06)
            }
        }
        val noiseBound = if (noiseMultiplier > 0.0) noiseFloorRms * noiseMultiplier else 0.0
        val speakerBound = if (speakerFloorRatio > 0.0 && speakerRms > 0.0) {
            minOf(speakerRms * speakerFloorRatio, maxSpeakerFloor)
        } else 0.0
        val threshold = maxOf(minSpeechRms, noiseBound, speakerBound)
        val candidateSpeech = vadSpeech && rms >= threshold
        consecutiveSpeech = if (candidateSpeech) consecutiveSpeech + 1 else 0
        // Once the speaker has begun talking, allow a single valid speech chunk to cancel quiet timers immediately.
        val requiredOnset = if (speakerRms > 0.0) 1 else onsetChunks
        val speech = candidateSpeech && consecutiveSpeech >= requiredOnset
        if (speech) {
            speakerRms = if (speakerRms == 0.0) rms else speakerRms * 0.85 + rms * 0.15
        }
        pending.addLast(Frame(pcm, offset, speech, speech || tail > 0))
        if (speech) {
            pending.forEach { it.keep = true }
            tail = tailChunks
        } else if (tail > 0) tail--
        if (pending.size > preRollLimit) send(pending.removeFirst(), emit)
    }

    fun finish(emit: (ByteArray, Long, Boolean, Int) -> Unit) {
        while (pending.isNotEmpty()) send(pending.removeFirst(), emit)
    }

    private fun send(frame: Frame, emit: (ByteArray, Long, Boolean, Int) -> Unit) {
        emit(if (frame.keep) frame.pcm else ByteArray(frame.pcm.size), frame.offset,
            frame.speech, if (frame.keep) 0 else frame.pcm.size / 2)
    }
}
