package ru.asard.videovibe;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.IBinder;
import android.os.ResultReceiver;

public final class ScreenProjectionService extends Service {
    static final int STARTED = 1;
    static final int STOPPED = 2;
    private static final int NOTIFICATION = 24017;
    private static final String CHANNEL = "videovibe-screen";
    private static final String TOKEN = "projectionToken";
    private static final String RECEIVER = "projectionResult";
    private static final String STOP = "ru.asard.videovibe.STOP_PROJECTION";
    private static String activeToken;
    private ResultReceiver receiver;

    static void start(Context context, String token, ResultReceiver receiver) {
        Intent service = new Intent(context, ScreenProjectionService.class);
        service.putExtra(TOKEN, token);
        service.putExtra(RECEIVER, receiver);
        context.startForegroundService(service);
    }

    // Both service callbacks and these requests run on the Android UI thread.
    static void stop(Context context, String token) {
        if (token.equals(activeToken)) context.stopService(new Intent(context, ScreenProjectionService.class));
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) { stopSelf(startId); return START_NOT_STICKY; }
        String token = intent.getStringExtra(TOKEN);
        if (STOP.equals(intent.getAction())) {
            if (token != null && token.equals(activeToken)) stopSelf(startId);
            return START_NOT_STICKY;
        }
        ResultReceiver result = intent.getParcelableExtra(RECEIVER);
        if (token == null || result == null) { stopSelf(startId); return START_NOT_STICKY; }
        if (receiver != null) receiver.send(STOPPED, null);
        activeToken = token;
        receiver = result;
        try {
            NotificationManager notifications = getSystemService(NotificationManager.class);
            notifications.createNotificationChannel(new NotificationChannel(CHANNEL, "Screen sharing", NotificationManager.IMPORTANCE_LOW));
            Intent stop = new Intent(this, ScreenProjectionService.class).setAction(STOP).putExtra(TOKEN, token);
            PendingIntent action = PendingIntent.getService(this, NOTIFICATION, stop,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
            Notification notification = new Notification.Builder(this, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_menu_slideshow)
                .setContentTitle("VideoVibe")
                .setContentText("You are sharing your screen")
                .setOngoing(true)
                .addAction(new Notification.Action.Builder(null, "Stop sharing", action).build())
                .build();
            startForeground(NOTIFICATION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION);
            receiver.send(STARTED, null);
        } catch (RuntimeException error) {
            stopSelf(startId);
        }
        return START_NOT_STICKY;
    }

    @Override public void onDestroy() {
        if (receiver != null) receiver.send(STOPPED, null);
        activeToken = null;
        stopForeground(STOP_FOREGROUND_REMOVE);
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
