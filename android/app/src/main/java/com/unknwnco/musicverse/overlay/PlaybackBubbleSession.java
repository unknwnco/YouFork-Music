package com.unknwnco.musicverse.overlay;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.media.MediaMetadata;
import android.media.browse.MediaBrowser;
import android.media.session.MediaController;
import android.media.session.PlaybackState;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.provider.Settings;

/**
 * Connects the floating controller to the app's own audio_service media session.
 * The host calls these methods on its main thread.
 */
public final class PlaybackBubbleSession implements AutoCloseable {
    private final Context context;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final PlaybackBubbleController bubble;
    private final MediaBrowser browser;
    private MediaController controller;
    private boolean enabled;
    private boolean visible = true;
    private boolean dismissed;
    private boolean closed;
    private String mediaId;

    private final Runnable tick = new Runnable() {
        @Override public void run() {
            refresh();
        }
    };

    private final MediaController.Callback callback = new MediaController.Callback() {
        @Override public void onMetadataChanged(MediaMetadata metadata) {
            String nextId = metadata == null ? null : metadata.getString(MediaMetadata.METADATA_KEY_MEDIA_ID);
            if (!java.util.Objects.equals(nextId, mediaId)) dismissed = false;
            mediaId = nextId;
            refresh();
        }

        @Override public void onPlaybackStateChanged(PlaybackState state) { refresh(); }
        @Override public void onSessionDestroyed() { disconnectController(); }
    };

    public PlaybackBubbleSession(Context context) {
        this.context = context.getApplicationContext();
        bubble = new PlaybackBubbleController(this.context, this::dispatch);
        ComponentName service = new ComponentName(this.context, "com.ryanheise.audioservice.AudioService");
        browser = new MediaBrowser(this.context, service, new MediaBrowser.ConnectionCallback() {
            @Override public void onConnected() {
                if (closed || !enabled) return;
                disconnectController();
                controller = new MediaController(PlaybackBubbleSession.this.context, browser.getSessionToken());
                controller.registerCallback(callback, main);
                callback.onMetadataChanged(controller.getMetadata());
            }

            @Override public void onConnectionSuspended() { disconnectController(); }
            @Override public void onConnectionFailed() { disconnectController(); }
        }, null);
    }

    public boolean hasPermission() {
        return Settings.canDrawOverlays(context);
    }

    public Intent permissionIntent() {
        return new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.fromParts("package", context.getPackageName(), null));
    }

    public void setEnabled(boolean enabled) {
        if (closed || this.enabled == enabled) return;
        this.enabled = enabled;
        dismissed = false;
        if (enabled) browser.connect();
        else {
            disconnectController();
            browser.disconnect();
        }
    }

    public void setCompactModeEnabled(boolean compactModeEnabled) {
        bubble.setCompactModeEnabled(compactModeEnabled);
    }

    public void setAppVisible(boolean visible) {
        this.visible = visible;
        refresh();
    }

    private void refresh() {
        main.removeCallbacks(tick);
        MediaMetadata metadata = controller == null ? null : controller.getMetadata();
        PlaybackState state = controller == null ? null : controller.getPlaybackState();
        if (closed || !enabled || visible || dismissed || !hasPermission() || metadata == null ||
                state == null || state.getState() == PlaybackState.STATE_NONE ||
                state.getState() == PlaybackState.STATE_STOPPED || state.getState() == PlaybackState.STATE_ERROR) {
            bubble.hide();
            return;
        }

        long duration = metadata.getLong(MediaMetadata.METADATA_KEY_DURATION);
        long position = Math.max(0, state.getPosition());
        boolean playing = state.getState() == PlaybackState.STATE_PLAYING;
        if (playing && state.getLastPositionUpdateTime() > 0) {
            long elapsed = Math.max(0, SystemClock.elapsedRealtime() - state.getLastPositionUpdateTime());
            position += (long) (elapsed * state.getPlaybackSpeed());
        }
        if (duration > 0) position = Math.min(position, duration);
        Bitmap artwork = metadata.getDescription().getIconBitmap();
        if (artwork == null) artwork = metadata.getBitmap(MediaMetadata.METADATA_KEY_ART);
        if (artwork == null) artwork = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        bubble.update(
                playing,
                metadata.getString(MediaMetadata.METADATA_KEY_TITLE),
                metadata.getString(MediaMetadata.METADATA_KEY_ARTIST),
                Math.max(0, position), duration, artwork);
        bubble.show();
        if (playing) main.postDelayed(tick, 500);
    }

    private void dispatch(String command) {
        if ("dismiss_bubble".equals(command)) {
            dismissed = true;
            refresh();
            return;
        }
        if (controller == null) return;
        MediaController.TransportControls transport = controller.getTransportControls();
        switch (command) {
            case "previous": transport.skipToPrevious(); break;
            case "next": transport.skipToNext(); break;
            case "pause": transport.pause(); break;
            case "play": transport.play(); break;
            case "toggle":
            case "play_pause":
                PlaybackState state = controller.getPlaybackState();
                if (state != null && state.getState() == PlaybackState.STATE_PLAYING) transport.pause();
                else transport.play();
                break;
            default: break;
        }
    }

    private void disconnectController() {
        if (controller != null) controller.unregisterCallback(callback);
        controller = null;
        main.removeCallbacks(tick);
        bubble.hide();
    }

    @Override public void close() {
        if (closed) return;
        closed = true;
        disconnectController();
        browser.disconnect();
    }
}
