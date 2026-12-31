package ru.asard.videovibe;

import android.Manifest;
import android.app.KeyguardManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Person;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ServiceInfo;
import android.os.Build;
import android.os.Bundle;
import android.os.IBinder;
import android.os.PowerManager;
import android.os.ResultReceiver;
import android.util.Log;
import android.widget.Toast;

// The Qt event loop and libwebrtc stay in the same process as this service.
// Requests, notification actions and lifecycle callbacks run on the main looper.
public final class CallForegroundService extends Service {
    static final int UPDATED = 1;
    static final int UNAVAILABLE = 2;
    static final int ENDED = 3;
    static final int MUTE = 4;
    static final int UNMUTE = 5;
    static final String TYPES = "types";
    static final String CHANNEL = "videovibe-calls";
    private static final String TOKEN = "session";
    private static final String RECEIVER = "result";
    private static final int NOTIFICATION = 24018;
    private static CallNotificationState requested;
    private static CallForegroundService running;

    private int types;
    private CallNotificationState state;
    private ResultReceiver observer;
    private PowerManager.WakeLock wakeLock;

    static boolean active(String token) {
        return requested != null && requested.active(token);
    }

    static void update(Context context, String token, int types, boolean microphone,
                       boolean reconnecting, ResultReceiver observer) {
        if (requested == null || !requested.token.equals(token))
            requested = new CallNotificationState(token, System.currentTimeMillis());
        if (!requested.active(token)) return; // Hang-up is already on its way to Qt.
        requested.update(microphone, reconnecting);
        if (running != null && requested == running.state) {
            running.apply(types, observer);
            return;
        }
        Intent service = new Intent(context, CallForegroundService.class)
            .putExtra(TOKEN, token).putExtra(TYPES, types).putExtra(RECEIVER, observer);
        try { context.startForegroundService(service); }
        catch (RuntimeException error) { observer.send(UNAVAILABLE, null); }
    }

    static void refresh(String token, boolean microphone, boolean reconnecting) {
        if (active(token) && requested.update(microphone, reconnecting)) refreshVisibility();
    }

    static void refreshVisibility() {
        if (running == null || running.state != requested || !active(running.state.token)) return;
        try {
            NotificationManager manager = running.getSystemService(NotificationManager.class);
            if (manager.areNotificationsEnabled()) manager.notify(NOTIFICATION, running.notification());
        } catch (RuntimeException error) {
            Log.w("VideoVibeMedia", "Call notification refresh: " + error.getClass().getSimpleName());
        }
    }

    static void stop(Context context, String token) {
        if (requested == null || !token.equals(requested.token)) return;
        if (running != null && running.state == requested) running.observer = null;
        requested = null;
        context.stopService(new Intent(context, CallForegroundService.class));
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) { stopSelf(startId); return START_NOT_STICKY; }
        if (intent.getAction() != null) {
            if (running == this && state == requested && observer != null) handleAction(intent, startId);
            else if (running != this) stopSelf(startId);
            return START_NOT_STICKY;
        }
        String id = intent.getStringExtra(TOKEN);
        ResultReceiver result = intent.getParcelableExtra(RECEIVER);
        if (!active(id) || result == null) {
            if (running != this) stopSelf(startId);
            return START_NOT_STICKY;
        }
        state = requested;
        apply(intent.getIntExtra(TYPES, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK), result);
        if (types == 0) stopSelf(startId);
        return START_NOT_STICKY;
    }

    private boolean mayRecord() {
        return checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
    }

    private void handleAction(Intent intent, int startId) {
        boolean unlocked = !getSystemService(KeyguardManager.class).isDeviceLocked();
        switch (state.action(intent.getAction(), intent.getIdentifier(), unlocked && mayRecord())) {
            case LEAVE:
                observer.send(ENDED, null);
                observer = null;
                stopSelf(startId);
                break;
            case MUTE:
                observer.send(MUTE, null);
                break;
            case UNMUTE:
                observer.send(UNMUTE, null);
                break;
            case IGNORE:
                if (!unlocked && CallNotificationState.UNMUTE.equals(intent.getAction())
                        && state.microphoneId().equals(intent.getIdentifier()))
                    Toast.makeText(this, R.string.vv_call_unlock, Toast.LENGTH_SHORT).show();
                break;
        }
    }

    private PendingIntent command(String action, String id) {
        Intent intent = new Intent(this, CallForegroundService.class).setAction(action).setIdentifier(id);
        return PendingIntent.getService(this, NOTIFICATION, intent, PendingIntent.FLAG_IMMUTABLE);
    }

    private Notification notification() {
        Intent show = new Intent(this, VideoVibeActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent open = PendingIntent.getActivity(this, NOTIFICATION, show, PendingIntent.FLAG_IMMUTABLE);
        PendingIntent leave = command(CallNotificationState.END, state.token);
        boolean on = state.microphone();
        CharSequence title = getText(state.reconnecting() ? R.string.vv_call_reconnecting : R.string.vv_call_active);
        Notification.Builder builder = new Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.videovibe_call)
            .setContentTitle(title)
            .setContentText(getText(on ? R.string.vv_call_microphone_on : R.string.vv_call_in_progress))
            .setCategory(Notification.CATEGORY_CALL)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setWhen(state.startedAt)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setContentIntent(open);
        if (on || mayRecord()) {
            Notification.Action.Builder mic = new Notification.Action.Builder(null,
                getText(on ? R.string.vv_call_mute : R.string.vv_call_unmute),
                command(on ? CallNotificationState.MUTE : CallNotificationState.UNMUTE, state.microphoneId()))
                .setSemanticAction(on ? Notification.Action.SEMANTIC_ACTION_MUTE : Notification.Action.SEMANTIC_ACTION_UNMUTE);
            if (!on && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) mic.setAuthenticationRequired(true);
            builder.addAction(mic.build());
        } else {
            // The first microphone permission must come from the visible call.
            builder.addAction(new Notification.Action.Builder(null, getText(R.string.vv_call_open), open).build());
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Person call = new Person.Builder().setName(title).build();
            builder.setStyle(Notification.CallStyle.forOngoingCall(call, leave));
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE);
        } else {
            builder.addAction(new Notification.Action.Builder(null, getText(R.string.vv_call_leave), leave).build());
        }
        return builder.build();
    }

    private void apply(int next, ResultReceiver result) {
        observer = result;
        try {
            NotificationManager notifications = getSystemService(NotificationManager.class);
            notifications.createNotificationChannel(new NotificationChannel(CHANNEL,
                getText(R.string.vv_call_channel), NotificationManager.IMPORTANCE_LOW));
            int supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R ? next
                : ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK;
            startForeground(NOTIFICATION, notification(), supported);
            types = next;
            running = this;
            if (wakeLock == null) {
                wakeLock = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "VideoVibe:Call");
                wakeLock.setReferenceCounted(false);
                wakeLock.acquire();
            }
            reply(UPDATED, result);
        } catch (RuntimeException error) {
            Log.w("VideoVibeMedia", "Background call service: " + error.getClass().getSimpleName());
            reply(UNAVAILABLE, result);
        }
    }

    private void reply(int status, ResultReceiver result) {
        Bundle data = new Bundle();
        data.putInt(TYPES, types);
        result.send(status, data);
    }

    @Override public void onDestroy() {
        if (running == this) running = null;
        if (observer != null && state != null && state == requested && state.active(state.token) && types != 0) {
            requested = null;
            observer.send(ENDED, null);
        }
        if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();
        stopForeground(STOP_FOREGROUND_REMOVE);
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
