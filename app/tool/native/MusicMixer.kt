package __PKG__

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Handler
import android.os.Looper
import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.max
import kotlin.math.min

/**
 * Mixes a song from the phone into the microphone stream of the voice room, so everyone hears it.
 * WebRTC hands over 10 ms of captured sound (floats in the 16-bit range) after noise and echo
 * cancelling; the song is added to it here. The same samples are played on this phone as a monitor.
 */
class MusicMixer(private val onEnded: () -> Unit) : AudioProcessingAdapter.ExternalAudioFrameProcessing {
    @Volatile var volume = 0.6f
    @Volatile var monitor = 1f
    @Volatile var micGain = 1f
    @Volatile var paused = false

    private class Song { @Volatile var stopped = false }

    private val lock = Object()
    private val ring = ShortArray(1 shl 18) // about 5 s of mono sound
    private var head = 0
    private var count = 0
    private var frac = 0.0
    @Volatile private var song: Song? = null
    @Volatile private var srcRate = 44100
    @Volatile private var decoded = false
    private var track: AudioTrack? = null
    private var trackRate = 0
    private var out = ShortArray(960)
    private val main = Handler(Looper.getMainLooper())

    override fun initialize(sampleRateHz: Int, numChannels: Int) {}
    override fun reset(newRate: Int) {}

    fun play(path: String) {
        stop()
        val s = Song()
        synchronized(lock) { head = 0; count = 0; frac = 0.0; decoded = false; song = s; paused = false }
        Thread({ decode(path, s) }, "adda-music").start()
    }

    fun stop() {
        synchronized(lock) {
            song?.stopped = true
            song = null
            count = 0
            lock.notifyAll()
            track?.let { t -> try { t.pause(); t.flush(); t.release() } catch (_: Throwable) {} }
            track = null
            trackRate = 0
        }
    }

    override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
        val samples = buffer.capacity() / 4
        if (samples <= 0) return
        val pcm = buffer.duplicate().order(ByteOrder.nativeOrder()).asFloatBuffer()
        val rate = samples * 100 // one call is 10 ms
        val gain = micGain
        synchronized(lock) {
            val s = song
            val playing = s != null && !paused
            if (out.size < samples) out = ShortArray(samples)
            val step = srcRate.toDouble() / rate
            for (i in 0 until samples) {
                var m = 0f
                if (playing && count > 1) {
                    val a = ring[head].toFloat()
                    val b = ring[(head + 1) % ring.size].toFloat()
                    m = (a + (b - a) * frac.toFloat()) * volume
                    frac += step
                    while (frac >= 1.0 && count > 0) { frac -= 1.0; head = (head + 1) % ring.size; count-- }
                }
                pcm.put(i, max(-32768f, min(32767f, pcm.get(i) * gain + m)))
                out[i] = max(-32768f, min(32767f, m * monitor)).toInt().toShort()
            }
            if (playing) {
                hear(rate, samples)
                lock.notifyAll()
                if (decoded && count <= 1) {
                    song = null
                    main.post { if (!s!!.stopped) onEnded() }
                }
            }
        }
    }

    /** Play the song on this phone too (voice call audio, so echo cancelling knows about it). */
    private fun hear(rate: Int, n: Int) {
        try {
            if (track == null || trackRate != rate) {
                track?.release()
                val min = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
                track = AudioTrack.Builder()
                    .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                    .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                    .setBufferSizeInBytes(max(min * 2, rate / 5))
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build().also { it.play() }
                trackRate = rate
            }
            track?.write(out, 0, n, AudioTrack.WRITE_NON_BLOCKING)
        } catch (_: Throwable) {}
    }

    private fun decode(path: String, s: Song) {
        var ex: MediaExtractor? = null
        var codec: MediaCodec? = null
        try {
            ex = MediaExtractor()
            ex.setDataSource(path)
            var index = -1
            var format: MediaFormat? = null
            for (i in 0 until ex.trackCount) {
                val f = ex.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) { index = i; format = f; break }
            }
            val f = format ?: throw IllegalStateException("no audio")
            ex.selectTrack(index)
            var channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            srcRate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            codec = MediaCodec.createDecoderByType(f.getString(MediaFormat.KEY_MIME)!!)
            codec.configure(f, null, null, 0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            while (!s.stopped) {
                if (!inputDone) {
                    val inIdx = codec.dequeueInputBuffer(10000)
                    if (inIdx >= 0) {
                        val size = ex.readSampleData(codec.getInputBuffer(inIdx)!!, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(inIdx, 0, size, ex.sampleTime, 0)
                            ex.advance()
                        }
                    }
                }
                val outIdx = codec.dequeueOutputBuffer(info, 10000)
                if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val nf = codec.outputFormat
                    channels = nf.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    srcRate = nf.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                } else if (outIdx >= 0) {
                    val data = codec.getOutputBuffer(outIdx)!!.order(ByteOrder.nativeOrder()).asShortBuffer()
                    val frames = info.size / 2 / max(1, channels)
                    var i = 0
                    while (i < frames && !s.stopped) {
                        synchronized(lock) {
                            while (count >= ring.size && !s.stopped) lock.wait(200)
                            while (i < frames && count < ring.size && !s.stopped) {
                                var sum = 0
                                for (c in 0 until channels) sum += data.get(i * channels + c).toInt()
                                ring[(head + count) % ring.size] = (sum / max(1, channels)).toShort()
                                count++
                                i++
                            }
                        }
                    }
                    codec.releaseOutputBuffer(outIdx, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
            synchronized(lock) { if (song === s) decoded = true }
        } catch (_: Throwable) {
            synchronized(lock) { if (song === s) { song = null; main.post { if (!s.stopped) onEnded() } } }
        } finally {
            try { codec?.stop() } catch (_: Throwable) {}
            try { codec?.release() } catch (_: Throwable) {}
            ex?.release()
        }
    }
}
