package com.unknwnco.musicverse.overlay;

import com.youpipe.music.R;

import android.content.Context;
import android.graphics.Color;
import android.graphics.Bitmap;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.provider.Settings;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.ImageView;
import android.widget.FrameLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

final class PlaybackBubbleController {
    interface CommandTarget { void send(String command); }

    private final Context context;
    private final WindowManager windowManager;
    private final CommandTarget commands;
    private View bubble;
    private View panel;
    private View panelSurfaceView;
    private boolean minimizingPanel;
    private View trashTarget;
    private WindowManager.LayoutParams bubbleParams;
    private WindowManager.LayoutParams panelParams;
    private TextView panelTitle;
    private TextView panelToggle;
    private TextView panelSource;
    private TextView panelModeToggle;
    private LinearLayout panelCard;
    private LinearLayout panelBody;
    private LinearLayout panelMetadata;
    private LinearLayout panelTextBlock;
    private LinearLayout panelControls;
    private LinearLayout panelRightActions;
    private ImageView panelArtwork;
    private ProgressBar panelProgress;
    private TextView panelPrevious;
    private TextView panelNext;
    private boolean condensedMode = true;
    private boolean compactModeEnabled;
    private Bitmap artwork;
    private long playbackPosition;
    private long playbackDuration;
    private boolean playing;
    private String title = "YouFork Music";
    private String artist = "";

    PlaybackBubbleController(Context context, CommandTarget commands) {
        this.context = context;
        this.commands = commands;
        windowManager = (WindowManager) context.getSystemService(Context.WINDOW_SERVICE);
    }

    boolean canShow() { return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context); }

    void show() {
        if (!canShow() || bubble != null) return;
        ImageView view = new ImageView(context);
        view.setImageResource(R.drawable.youfork_music_mark);
        view.setColorFilter(Color.WHITE);
        view.setScaleType(ImageView.ScaleType.FIT_CENTER);
        view.setContentDescription("YouFork Music");
        view.setElevation(dp(12));
        view.setBackground(circle(Color.rgb(28, 29, 34)));
        view.setPadding(dp(7), dp(7), dp(7), dp(7));
        bubble = view;
        bubbleParams = params(dp(50), dp(50), Gravity.TOP | Gravity.END);
        bubbleParams.x = dp(10);
        bubbleParams.y = dp(150);
        view.setOnTouchListener(new View.OnTouchListener() {
            float startX, startY;
            int originX, originY;
            boolean moved;
            @Override public boolean onTouch(View ignored, MotionEvent event) {
                if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
                    startX = event.getRawX(); startY = event.getRawY();
                    originX = bubbleParams.x; originY = bubbleParams.y; moved = false;
                    hidePanel();
                    return true;
                }
                if (event.getActionMasked() == MotionEvent.ACTION_MOVE) {
                    float dx = event.getRawX() - startX;
                    float dy = event.getRawY() - startY;
                    boolean wasMoved = moved;
                    moved |= Math.abs(dx) > dp(5) || Math.abs(dy) > dp(5);
                    if (moved && !wasMoved) showTrashTarget();
                    int safeMargin = dp(10);
                    int screenWidth = overlayDisplayBounds().width();
                    int maximumX = Math.max(safeMargin, screenWidth - dp(50) - safeMargin);
                    bubbleParams.x = Math.max(safeMargin, Math.min(maximumX, originX - Math.round(dx)));
                    bubbleParams.y = Math.max(0, originY + Math.round(dy));
                    windowManager.updateViewLayout(bubble, bubbleParams);
                    updateTrashTarget(event.getRawY());
                    return true;
                }
                if (event.getActionMasked() == MotionEvent.ACTION_UP) {
                    if (!moved) togglePanel();
                    else if (isOverTrash(event.getRawY())) {
                        commands.send("dismiss_bubble");
                        hide();
                    } else hideTrashTarget();
                    return true;
                }
                if (event.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                    hideTrashTarget();
                    return true;
                }
                return false;
            }
        });
        windowManager.addView(view, bubbleParams);
    }

    void hide() {
        hidePanel();
        hideTrashTarget();
        if (bubble != null) {
            try { windowManager.removeView(bubble); } catch (IllegalArgumentException ignored) {}
            bubble = null;
        }
    }

    void update(boolean playing, String title, String artist, long position, long duration, Bitmap artwork) {
        this.playing = playing;
        this.artwork = artwork;
        playbackPosition = Math.max(0, position);
        playbackDuration = Math.max(0, duration);
        if (title != null && !title.trim().isEmpty()) this.title = title.trim();
        this.artist = artist == null ? "" : artist.trim();
        if (panelTitle != null) panelTitle.setText(this.title);
        if (panelSource != null) panelSource.setText(this.artist.isEmpty() ? "YouFork Music" : this.artist);
        updateToggleIcon();
        if (panelArtwork != null) panelArtwork.setImageBitmap(artwork);
        if (panelProgress != null) {
            panelProgress.setProgress(playbackProgress(), true);
        }
    }

    void setCompactModeEnabled(boolean enabled) {
        compactModeEnabled = enabled;
        if (!enabled) condensedMode = true;
        applyPanelMode();
    }

    private void togglePanel() {
        if (panel == null) showPanel(); else hidePanel();
    }

    private void showPanel() {
        if (bubble == null || panel != null) return;
        int[] bubbleLocation = new int[2];
        bubble.getLocationOnScreen(bubbleLocation);
        float originX = bubbleLocation[0] + bubble.getWidth() / 2f;
        float originY = bubbleLocation[1] + bubble.getHeight() / 2f;
        bubble.animate().cancel();
        bubble.setAlpha(1f);
        bubble.setScaleX(1f);
        bubble.setScaleY(1f);
        bubble.setVisibility(View.GONE);
        FrameLayout panelRoot = new FrameLayout(context);
        panelRoot.setClipChildren(false);
        panelRoot.setClipToPadding(false);
        FrameLayout panelSurface = new FrameLayout(context);
        panelSurfaceView = panelSurface;
        panelSurface.setElevation(dp(14));
        panelSurface.setBackground(round(Color.rgb(23, 26, 35), Color.rgb(66, 71, 92), 20));
        panelSurface.setClipToOutline(true);
        FrameLayout.LayoutParams surfaceParams = new FrameLayout.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT);
        surfaceParams.setMargins(dp(6), dp(6), dp(6), dp(6));
        panelRoot.addView(panelSurface, surfaceParams);
        ImageView artworkView = new ImageView(context);
        panelArtwork = artworkView;
        artworkView.setScaleType(ImageView.ScaleType.CENTER_CROP);
        artworkView.setImageBitmap(artwork);
        artworkView.setAlpha(.42f);
        panelSurface.addView(artworkView, new FrameLayout.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT));
        View scrim = new View(context);
        scrim.setBackgroundColor(Color.argb(128, 10, 12, 18));
        panelSurface.addView(scrim, new FrameLayout.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT));
        LinearLayout card = new LinearLayout(context);
        panelCard = card;
        card.setOrientation(LinearLayout.HORIZONTAL);
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setBackgroundColor(Color.TRANSPARENT);
        panelSurface.addView(card, new FrameLayout.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT));

        LinearLayout body = new LinearLayout(context);
        panelBody = body;
        body.setGravity(Gravity.CENTER_VERTICAL);

        LinearLayout metadata = new LinearLayout(context);
        panelMetadata = metadata;
        metadata.setOrientation(LinearLayout.HORIZONTAL);
        metadata.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout textBlock = new LinearLayout(context);
        panelTextBlock = textBlock;
        textBlock.setOrientation(LinearLayout.VERTICAL);
        textBlock.setGravity(Gravity.CENTER_VERTICAL);
        panelTitle = new TextView(context);
        panelTitle.setText(title); panelTitle.setTextColor(Color.WHITE); panelTitle.setTextSize(16);
        panelTitle.setTypeface(null, Typeface.BOLD); panelTitle.setSingleLine(true); panelTitle.setEllipsize(android.text.TextUtils.TruncateAt.END);
        TextView source = new TextView(context);
        panelSource = source;
        source.setText(artist.isEmpty() ? "YouFork Music" : artist); source.setTextColor(Color.rgb(157, 164, 183)); source.setTextSize(12);
        source.setSingleLine(true); source.setEllipsize(android.text.TextUtils.TruncateAt.END);
        LinearLayout.LayoutParams titleParams = new LinearLayout.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT);
        LinearLayout.LayoutParams artistParams = new LinearLayout.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT);
        artistParams.topMargin = dp(2);
        textBlock.addView(panelTitle, titleParams);
        textBlock.addView(source, artistParams);
        metadata.addView(textBlock, new LinearLayout.LayoutParams(0, WindowManager.LayoutParams.MATCH_PARENT, 1));
        metadata.setOnTouchListener(new View.OnTouchListener() {
            final int touchSlop = android.view.ViewConfiguration.get(context).getScaledTouchSlop();
            final int[] textLocation = new int[2];
            float startX, startY;
            int originY;
            boolean startedOnText, moved, horizontal;
            @Override public boolean onTouch(View ignored, MotionEvent event) {
                if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
                    startX = event.getRawX();
                    startY = event.getRawY();
                    textBlock.getLocationOnScreen(textLocation);
                    startedOnText = startX >= textLocation[0] && startX < textLocation[0] + textBlock.getWidth()
                            && startY >= textLocation[1] && startY < textLocation[1] + textBlock.getHeight();
                    originY = panelParams.y;
                    moved = false;
                    horizontal = false;
                    return true;
                }
                float dx = event.getRawX() - startX;
                float dy = event.getRawY() - startY;
                if (!moved && Math.max(Math.abs(dx), Math.abs(dy)) > touchSlop) {
                    moved = true;
                    horizontal = Math.abs(dx) > Math.abs(dy);
                }
                if (event.getActionMasked() == MotionEvent.ACTION_MOVE) {
                    if (!moved || horizontal) return true;
                    int screenHeight = overlayDisplayBounds().height();
                    panelParams.x = dp(4);
                    int panelHeight = condensedMode ? dp(154) : dp(80);
                    panelParams.y = Math.max(dp(24), Math.min(screenHeight - panelHeight - dp(24), originY + Math.round(dy)));
                    windowManager.updateViewLayout(panel, panelParams);
                    return true;
                }
                if (event.getActionMasked() == MotionEvent.ACTION_UP) {
                    if (!moved) openApp();
                    else if (horizontal && startedOnText && Math.abs(dx) >= Math.max(dp(22), touchSlop)
                            && Math.abs(dx) > Math.abs(dy)) commands.send(dx < 0 ? "previous" : "next");
                    return true;
                }
                return event.getActionMasked() == MotionEvent.ACTION_CANCEL;
            }
        });

        TextView previous = control("", () -> commands.send("previous"));
        previous.setCompoundDrawablesWithIntrinsicBounds(R.drawable.mv_ic_previous, 0, 0, 0);
        previous.setContentDescription("Anterior");
        panelPrevious = previous;
        panelToggle = control("", this::togglePlayback);
        updateToggleIcon();
        panelToggle.setTextSize(20); panelToggle.setBackground(circle(Color.rgb(255, 24, 56)));
        TextView next = control("", () -> commands.send("next"));
        next.setCompoundDrawablesWithIntrinsicBounds(R.drawable.mv_ic_next, 0, 0, 0);
        next.setContentDescription("Siguiente");
        panelNext = next;
        LinearLayout controls = new LinearLayout(context);
        panelControls = controls;
        controls.setGravity(Gravity.CENTER);
        controls.addView(previous, new LinearLayout.LayoutParams(dp(42), dp(48)));
        controls.addView(panelToggle, new LinearLayout.LayoutParams(dp(48), dp(48)));
        controls.addView(next, new LinearLayout.LayoutParams(dp(42), dp(48)));
        ProgressBar progress = new ProgressBar(context, null, android.R.attr.progressBarStyleHorizontal);
        panelProgress = progress;
        progress.setMax(1000);
        progress.setProgress(playbackProgress());
        progress.setProgressTintList(android.content.res.ColorStateList.valueOf(Color.rgb(255, 24, 56)));
        progress.setProgressBackgroundTintList(android.content.res.ColorStateList.valueOf(Color.rgb(72, 76, 91)));

        TextView remove = control("—", this::minimizePanel);
        remove.setTextColor(Color.rgb(255, 121, 139));
        remove.setContentDescription("Minimizar burbuja");
        TextView modeToggle = control("⌄", this::togglePanelMode);
        panelModeToggle = modeToggle;
        modeToggle.setTextColor(Color.rgb(255, 121, 139));
        modeToggle.setContentDescription("Mostrar controlador condensado");
        LinearLayout rightActions = new LinearLayout(context);
        panelRightActions = rightActions;
        rightActions.setOrientation(LinearLayout.VERTICAL);
        rightActions.setGravity(Gravity.TOP | Gravity.END);
        rightActions.addView(remove, new LinearLayout.LayoutParams(dp(38), dp(26)));
        rightActions.addView(modeToggle, new LinearLayout.LayoutParams(dp(38), dp(26)));

        body.addView(metadata);
        body.addView(controls);
        card.addView(body, new LinearLayout.LayoutParams(0, WindowManager.LayoutParams.MATCH_PARENT, 1));
        card.addView(rightActions, new LinearLayout.LayoutParams(dp(38), WindowManager.LayoutParams.MATCH_PARENT));

        panel = panelRoot;
        int screenWidth = overlayDisplayBounds().width();
        panelParams = params(screenWidth - dp(8), dp(80), Gravity.TOP | Gravity.START);
        panelParams.x = dp(4);
        panelParams.y = Math.max(dp(28), bubbleParams.y - dp(9));
        panelSurface.setAlpha(0f);
        windowManager.addView(panelRoot, panelParams);
        applyPanelMode();
        panelSurface.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
            @Override public void onLayoutChange(View surface, int left, int top, int right, int bottom,
                                                 int oldLeft, int oldTop, int oldRight, int oldBottom) {
                surface.removeOnLayoutChangeListener(this);
                int[] location = new int[2];
                surface.getLocationOnScreen(location);
                surface.setPivotX(originX - location[0]);
                surface.setPivotY(originY - location[1]);
                surface.setScaleX(.92f);
                surface.setScaleY(.92f);
                surface.animate().alpha(1f).scaleX(1f).scaleY(1f)
                        .setDuration(200)
                        .setInterpolator(new android.view.animation.DecelerateInterpolator())
                        .start();
            }
        });
    }

    private int playbackProgress() {
        return playbackDuration > 0
                ? (int) Math.max(0, Math.min(1000, playbackPosition * 1000L / playbackDuration)) : 0;
    }

    private void togglePanelMode() {
        if (!compactModeEnabled) return;
        condensedMode = !condensedMode;
        applyPanelMode();
    }

    private void applyPanelMode() {
        if (panel == null || panelParams == null) return;
        panelModeToggle.setVisibility(compactModeEnabled ? View.VISIBLE : View.GONE);
        int screenHeight = overlayDisplayBounds().height();
        if (condensedMode) {
            panelParams.height = dp(154);
            panelParams.y = Math.min(panelParams.y, screenHeight - dp(178));
            panelCard.setPadding(dp(14), dp(10), dp(8), dp(10));
            panelBody.setOrientation(LinearLayout.VERTICAL);
            panelMetadata.setLayoutParams(new LinearLayout.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, dp(76)));
            panelTextBlock.setPadding(dp(2), 0, dp(8), 0);
            panelSource.setText(artist.isEmpty() ? "YouFork Music" : artist);
            panelControls.removeAllViews();
            if (panelToggle.getParent() instanceof ViewGroup) ((ViewGroup) panelToggle.getParent()).removeView(panelToggle);
            panelToggle.setLayoutParams(new LinearLayout.LayoutParams(dp(52), dp(52)));
            panelToggle.setTextSize(22);
            panelMetadata.addView(panelToggle);
            panelControls.setLayoutParams(new LinearLayout.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, dp(42)));
            panelPrevious.setLayoutParams(new LinearLayout.LayoutParams(dp(42), dp(42)));
            panelProgress.setLayoutParams(new LinearLayout.LayoutParams(0, dp(16), 1));
            panelNext.setLayoutParams(new LinearLayout.LayoutParams(dp(42), dp(42)));
            panelControls.addView(panelPrevious);
            panelControls.addView(panelProgress);
            panelControls.addView(panelNext);
            panelModeToggle.setText("⌃");
            panelModeToggle.setContentDescription("Volver al controlador compacto");
        } else {
            panelParams.height = dp(80);
            panelCard.setPadding(dp(14), dp(8), dp(8), dp(8));
            panelBody.setOrientation(LinearLayout.HORIZONTAL);
            panelMetadata.setLayoutParams(new LinearLayout.LayoutParams(0, dp(52), 1));
            panelTextBlock.setPadding(0, 0, 0, 0);
            panelSource.setText(artist.isEmpty() ? "YouFork Music" : artist);
            if (panelToggle.getParent() instanceof ViewGroup) ((ViewGroup) panelToggle.getParent()).removeView(panelToggle);
            if (panelProgress.getParent() instanceof ViewGroup) ((ViewGroup) panelProgress.getParent()).removeView(panelProgress);
            panelControls.removeAllViews();
            panelControls.setLayoutParams(new LinearLayout.LayoutParams(dp(132), dp(52)));
            panelPrevious.setLayoutParams(new LinearLayout.LayoutParams(dp(42), dp(48)));
            panelToggle.setLayoutParams(new LinearLayout.LayoutParams(dp(48), dp(48)));
            panelToggle.setTextSize(20);
            panelNext.setLayoutParams(new LinearLayout.LayoutParams(dp(42), dp(48)));
            panelControls.addView(panelPrevious);
            panelControls.addView(panelToggle);
            panelControls.addView(panelNext);
            panelModeToggle.setText("⌄");
            panelModeToggle.setContentDescription("Mostrar controlador condensado");
        }
        windowManager.updateViewLayout(panel, panelParams);
    }

    private void togglePlayback() {
        String command = playing ? "pause" : "play";
        playing = !playing;
        updateToggleIcon();
        commands.send(command);
    }

    private void updateToggleIcon() {
        if (panelToggle == null) return;
        panelToggle.setText("");
        panelToggle.setCompoundDrawables(null, null, null, null);
        panelToggle.setForeground(context.getDrawable(playing ? R.drawable.mv_ic_pause : R.drawable.mv_ic_play));
        panelToggle.setForegroundGravity(Gravity.CENTER);
        panelToggle.setContentDescription(playing ? "Pausar" : "Reproducir");
    }

    private void showTrashTarget() {
        if (trashTarget != null) return;
        TextView target = new TextView(context);
        target.setText("×  Eliminar");
        target.setTextColor(Color.WHITE);
        target.setTextSize(14);
        target.setTypeface(null, Typeface.BOLD);
        target.setGravity(Gravity.CENTER);
        target.setElevation(dp(20));
        target.setBackground(round(Color.rgb(42, 44, 55), Color.rgb(92, 97, 118), 24));
        trashTarget = target;
        WindowManager.LayoutParams params = params(dp(132), dp(50), Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        params.y = dp(34);
        windowManager.addView(target, params);
    }

    private void updateTrashTarget(float rawY) {
        if (!(trashTarget instanceof TextView)) return;
        boolean active = isOverTrash(rawY);
        trashTarget.setScaleX(active ? 1.1f : 1f);
        trashTarget.setScaleY(active ? 1.1f : 1f);
        trashTarget.setBackground(round(active ? Color.rgb(204, 48, 74) : Color.rgb(42, 44, 55),
                active ? Color.rgb(255, 137, 155) : Color.rgb(92, 97, 118), 24));
    }

    private boolean isOverTrash(float rawY) {
        return rawY >= overlayDisplayBounds().height() - dp(150);
    }

    private void hideTrashTarget() {
        if (trashTarget != null) {
            try { windowManager.removeView(trashTarget); } catch (IllegalArgumentException ignored) {}
            trashTarget = null;
        }
    }

    private void minimizePanel() {
        View surface = panelSurfaceView;
        if (surface == null || minimizingPanel) return;
        minimizingPanel = true;
        surface.animate().cancel();
        surface.animate().alpha(0f).scaleX(.92f).scaleY(.92f)
                .setDuration(170)
                .setInterpolator(new android.view.animation.AccelerateInterpolator())
                .withEndAction(() -> {
                    if (panelSurfaceView != surface) return;
                    View restoredBubble = bubble;
                    if (restoredBubble != null) {
                        restoredBubble.setAlpha(0f);
                        restoredBubble.setScaleX(.86f);
                        restoredBubble.setScaleY(.86f);
                    }
                    hidePanel();
                    if (restoredBubble != null) {
                        restoredBubble.animate().alpha(1f).scaleX(1f).scaleY(1f)
                                .setDuration(140)
                                .setInterpolator(new android.view.animation.DecelerateInterpolator())
                                .start();
                    }
                })
                .start();
    }

    private void hidePanel() {
        minimizingPanel = false;
        if (panelSurfaceView != null) {
            View surface = panelSurfaceView;
            panelSurfaceView = null;
            surface.animate().cancel();
        }
        if (panel != null) {
            int restoredY = panelParams == null ? bubbleParams.y : panelParams.y + dp(9);
            try { windowManager.removeView(panel); } catch (IllegalArgumentException ignored) {}
            panel = null; panelTitle = null; panelToggle = null; panelSource = null; panelModeToggle = null;
            panelCard = null; panelBody = null; panelMetadata = null; panelTextBlock = null;
            panelControls = null; panelRightActions = null; panelArtwork = null; panelProgress = null;
            panelPrevious = null; panelNext = null; panelParams = null;
            if (bubble != null) {
                bubbleParams.y = restoredY;
                bubble.setVisibility(View.VISIBLE);
                try { windowManager.updateViewLayout(bubble, bubbleParams); } catch (IllegalArgumentException ignored) {}
            }
        }
    }

    private void openApp() {
        android.content.Intent intent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if (intent != null) {
            intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                    | android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP
                    | android.content.Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
            context.startActivity(intent);
        }
        hidePanel();
    }

    private TextView control(String label, Runnable action) {
        TextView view = new TextView(context);
        view.setText(label); view.setTextColor(Color.WHITE); view.setTextSize(18); view.setGravity(Gravity.CENTER);
        view.setBackground(round(Color.TRANSPARENT, Color.TRANSPARENT, 14));
        view.setOnClickListener(v -> action.run());
        return view;
    }

    private WindowManager.LayoutParams params(int width, int height, int gravity) {
        int type = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams result = new WindowManager.LayoutParams(width, height, type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                android.graphics.PixelFormat.TRANSLUCENT);
        result.gravity = gravity;
        return result;
    }

    private GradientDrawable circle(int color) {
        GradientDrawable drawable = new GradientDrawable(); drawable.setShape(GradientDrawable.OVAL); drawable.setColor(color); return drawable;
    }

    private GradientDrawable round(int fill, int stroke, int radius) {
        GradientDrawable drawable = new GradientDrawable(); drawable.setColor(fill); drawable.setCornerRadius(dp(radius));
        if (stroke != Color.TRANSPARENT) drawable.setStroke(dp(1), stroke);
        return drawable;
    }

    private android.graphics.Rect overlayDisplayBounds() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return windowManager.getMaximumWindowMetrics().getBounds();
        }
        android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
        windowManager.getDefaultDisplay().getRealMetrics(metrics);
        return new android.graphics.Rect(0, 0, metrics.widthPixels, metrics.heightPixels);
    }

    private int dp(int value) { return Math.round(value * context.getResources().getDisplayMetrics().density); }
}
