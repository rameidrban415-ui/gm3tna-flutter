package com.rooh.rooh_voice

internal class ShareOpusEncoder(private val nextSequence: () -> Int, private val emit: (ByteArray) -> Unit) : AutoCloseable {
    private external fun create(): Long
    private external fun encode(handle: Long, frame: ShortArray, seq: Int, clock: Long): ByteArray?
    private external fun destroy(handle: Long)
    companion object { init { System.loadLibrary("rooh_share") } }
    private var handle = create().also { check(it != 0L) }
    private val frame = ShortArray(960)
    private var used = 0
    private var clock = android.os.SystemClock.elapsedRealtime() * 48L

    fun write(input: ShortArray, count: Int) {
        var pos = 0
        while (pos < count) {
            val n = minOf(frame.size - used, count - pos)
            input.copyInto(frame, used, pos, pos + n)
            used += n
            pos += n
            if (used == frame.size) {
                emit(checkNotNull(encode(handle, frame, nextSequence(), clock)))
                clock += frame.size
                used = 0
            }
        }
    }
    override fun close() {
        if (handle != 0L) destroy(handle)
        handle = 0
    }
}
