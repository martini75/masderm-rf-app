package com.sharifjano.masdermrf.ui

import android.content.pm.ActivityInfo
import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.annotation.OptIn
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import com.sharifjano.masdermrf.restOrientation

/** Vídeo a pantalla completa con sus controles. Solo aquí se puede girar el teléfono. */
@OptIn(UnstableApi::class)
@Composable
fun FullScreenVideo(url: String, close: () -> Unit) {
    val context = LocalContext.current
    val activity = LocalActivity.current
    var failed by remember { mutableStateOf(false) }
    val player = remember {
        ExoPlayer.Builder(context)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
            .setHandleAudioBecomingNoisy(true)
            .build().apply {
                setMediaItem(MediaItem.fromUri(url))
                playWhenReady = true
                prepare()
            }
    }
    DisposableEffect(Unit) {
        val listener = object : Player.Listener {
            override fun onPlayerError(error: PlaybackException) { failed = true }
        }
        player.addListener(listener)
        val bars = activity?.window?.let { WindowCompat.getInsetsController(it, it.decorView) }
        activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        bars?.hide(WindowInsetsCompat.Type.systemBars())
        onDispose {
            player.release()
            activity?.restOrientation()
            bars?.show(WindowInsetsCompat.Type.systemBars())
        }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { player.pause() }
    BackHandler(onBack = close)
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        AndroidView(
            { PlayerView(it).apply { this.player = player; keepScreenOn = true; setShowNextButton(false); setShowPreviousButton(false) } },
            Modifier.fillMaxSize(),
        )
        if (failed) {
            Txt(
                "No se ha podido cargar el vídeo. Comprueba tu conexión.", Type.callout,
                Modifier.align(Alignment.Center).padding(32.dp), Color.White, align = TextAlign.Center,
            )
        }
        IconButton(close, Modifier.align(Alignment.TopStart).statusBarsPadding().padding(12.dp).background(Color.Black.copy(alpha = 0.45f), CircleShape)) {
            Icon(Icons.Outlined.Close, "Cerrar vídeo", tint = Color.White)
        }
    }
}
