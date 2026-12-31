package ru.asard.videovibe;

// Owned by the Android main looper. No account IDs, room names or invite URLs
// are included in a notification or its PendingIntents.
final class CallNotificationState {
    static final String END = "ru.asard.videovibe.END_CALL";
    static final String MUTE = "ru.asard.videovibe.MUTE_CALL";
    static final String UNMUTE = "ru.asard.videovibe.UNMUTE_CALL";
    enum Action { IGNORE, MUTE, UNMUTE, LEAVE }

    // Permission dialogs can be dismissed or interrupted by a second request.
    // A missing result must not permanently suppress the next call's prompt.
    static final class Prompt {
        private String attempted;
        private String pending;

        boolean begin(String session, boolean answered) {
            if (session == null || answered || pending != null || session.equals(attempted)) return false;
            attempted = session;
            pending = session;
            return true;
        }

        boolean finish(boolean hasResult) {
            boolean answered = pending != null && hasResult;
            pending = null;
            return answered;
        }

        String owner() { return pending; }
    }

    static boolean blocked(boolean appEnabled, boolean channelDisabled) {
        return !appEnabled || channelDisabled;
    }

    final String token;
    final long startedAt;
    private long microphoneRevision;
    private boolean microphone;
    private boolean reconnecting;
    private boolean ended;

    CallNotificationState(String token, long startedAt) {
        this.token = token;
        this.startedAt = startedAt;
    }

    boolean active(String session) { return !ended && token.equals(session); }
    boolean microphone() { return microphone; }
    boolean reconnecting() { return reconnecting; }

    boolean update(boolean enabled, boolean recovering) {
        if (ended || (enabled == microphone && recovering == reconnecting)) return false;
        if (enabled != microphone) ++microphoneRevision;
        microphone = enabled;
        reconnecting = recovering;
        return true;
    }

    // Intent extras are not part of PendingIntent identity. A notification
    // retained by a watch must not unmute a later call or undo a newer mute.
    String microphoneId() { return token + "." + microphoneRevision; }

    Action action(String name, String id, boolean canEnable) {
        if (ended) return Action.IGNORE;
        if (END.equals(name) && token.equals(id)) {
            ended = true;
            return Action.LEAVE;
        }
        if (!microphoneId().equals(id)) return Action.IGNORE;
        if (MUTE.equals(name) && microphone) return Action.MUTE;
        if (UNMUTE.equals(name) && !microphone && canEnable) return Action.UNMUTE;
        return Action.IGNORE;
    }
}
