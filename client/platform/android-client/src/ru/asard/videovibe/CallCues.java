package ru.asard.videovibe;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;
import android.os.Handler;
import android.os.Looper;

/** One short, non-capturable, local PCM stream. No audio focus or mode changes. */
public final class CallCues {
    private static AudioTrack current;
    private static final Handler handler = new Handler(Looper.getMainLooper());
    private CallCues() {}

    public static synchronized void stop() {
        AudioTrack old = current;
        current = null;
        if (old != null) {
            try { old.pause(); old.flush(); } catch (IllegalStateException ignored) {}
            old.release();
        }
    }

    private static synchronized void finish(AudioTrack track) {
        if (track == current) stop();
    }

    public static synchronized boolean play(Context ctx, byte[] pcm, float gain, int outputId) {
        stop();
        if (pcm == null || pcm.length < 2 || gain <= 0) return false;
        try {
            AudioTrack track = new AudioTrack.Builder()
                .setAudioAttributes(new AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .setAllowedCapturePolicy(AudioAttributes.ALLOW_CAPTURE_BY_NONE).build())
                .setAudioFormat(new AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).setSampleRate(16000).build())
                .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(pcm.length).build();
            current = track;
            if (outputId > 0) {
                AudioManager audio = ctx.getSystemService(AudioManager.class);
                boolean routed = false;
                for (AudioDeviceInfo d : audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)) {
                    if (d.getId() == outputId) routed = track.setPreferredDevice(d);
                }
                if (!routed) { stop(); return false; }
            }
            if (track.write(pcm, 0, pcm.length) != pcm.length) { stop(); return false; }
            track.setVolume(gain);
            track.play();
            handler.postDelayed(() -> finish(track), pcm.length / 32L + 150);
            return true;
        } catch (RuntimeException e) {
            stop();
            return false;
        }
    }
}
