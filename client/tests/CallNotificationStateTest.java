package ru.asard.videovibe;

import static ru.asard.videovibe.CallNotificationState.Action;

// Pure Java. Android delivers intent.action + intent.identifier to the service.
public final class CallNotificationStateTest {
    private static void expect(boolean ok, String caseName) {
        if (!ok) throw new AssertionError(caseName);
    }

    public static void main(String[] args) {
        CallNotificationState.Prompt prompt = new CallNotificationState.Prompt();
        expect(!prompt.begin(null, false), "no prompt before a call");
        expect(prompt.begin("call-a", false), "first permission request");
        expect(!prompt.begin("call-b", false) && "call-a".equals(prompt.owner()), "no overlapping prompts");
        expect(!prompt.finish(false), "an interrupted request is not a permanent answer");
        expect(!prompt.begin("call-a", false), "no repeated prompts on focus changes");
        expect(prompt.begin("call-b", false), "next call may retry an interrupted request");
        expect(prompt.finish(true), "an explicit permission decision is remembered");
        expect(!prompt.finish(true), "ignore unrelated result");
        expect(!prompt.begin("call-c", true), "respect an explicit decision");
        expect(CallNotificationState.blocked(false, false), "app notifications denied");
        expect(CallNotificationState.blocked(true, true), "call channel disabled");
        expect(!CallNotificationState.blocked(true, false), "enabled again in system settings");
        CallNotificationState first = new CallNotificationState("call-a", 123);
        String unmute = first.microphoneId();
        expect(first.active("call-a") && !first.active(null), "valid session");
        expect(!first.update(false, false), "no notification churn");
        expect(first.action(null, null, true) == Action.IGNORE, "no command");
        expect(first.action(CallNotificationState.UNMUTE, unmute, false) == Action.IGNORE,
                "no activation without permission or while locked");
        expect(first.action(CallNotificationState.UNMUTE, unmute, true) == Action.UNMUTE,
                "explicit unmute");
        expect(!first.microphone(), "request alone cannot report a live microphone");
        expect(first.update(true, false) && first.microphone(), "confirmed microphone");
        String mute = first.microphoneId();
        expect(first.action(CallNotificationState.UNMUTE, unmute, true) == Action.IGNORE,
                "delayed command");
        expect(first.update(true, true) && first.reconnecting() && first.startedAt == 123,
                "reconnecting preserves duration");
        expect(first.action(CallNotificationState.MUTE, mute, false) == Action.MUTE,
                "locked mute during recovery");
        expect(first.update(false, true) && !first.microphone(), "mute confirmed");
        expect(first.update(false, false) && !first.reconnecting(), "connection restored");
        expect(first.action(CallNotificationState.UNMUTE, unmute, true) == Action.IGNORE,
                "stale unmute after another mute");
        expect(first.action(CallNotificationState.MUTE, first.microphoneId(), true) == Action.IGNORE,
                "mute cannot toggle mute off");
        expect(first.action(CallNotificationState.END, "call-b", true) == Action.IGNORE,
                "foreign call cannot hang up");
        expect(first.action(CallNotificationState.END, "call-a", false) == Action.LEAVE,
                "hang up while locked");
        expect(!first.active("call-a") && !first.update(true, false), "no resurrection");
        expect(first.action(CallNotificationState.END, "call-a", true) == Action.IGNORE,
                "hang up once");
        expect(first.action(CallNotificationState.UNMUTE, first.microphoneId(), true) == Action.IGNORE,
                "cannot unmute after leaving");
        CallNotificationState next = new CallNotificationState("call-b", 456);
        expect(next.action(CallNotificationState.END, first.token, true) == Action.IGNORE,
                "old hang up cannot affect a new call");
        expect(next.action(CallNotificationState.UNMUTE, unmute, true) == Action.IGNORE,
                "old unmute cannot affect a new call");
        expect(next.active("call-b") && !next.microphone() && next.startedAt == 456,
                "new session state");
        System.out.println("CallNotificationState PASS");
    }
}
