package com.example.huit_deadline

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import kotlin.math.abs

class MainActivity : FlutterActivity() {
    override fun onResume() {
        super.onResume()
        preferStableGameRefreshRate()
    }

    @Suppress("DEPRECATION")
    private fun preferStableGameRefreshRate() {
        val gameDisplay = (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            windowManager.defaultDisplay
        }) ?: return
        val activeMode = gameDisplay.mode
        // Request a supported 60 Hz mode for this window; keep native resolution.
        val stableMode = gameDisplay.supportedModes
            .filter {
                it.physicalWidth == activeMode.physicalWidth &&
                    it.physicalHeight == activeMode.physicalHeight &&
                    abs(it.refreshRate - 60f) < 1f
            }
            .minByOrNull { abs(it.refreshRate - 60f) } ?: return
        val attributes = window.attributes
        if (attributes.preferredDisplayModeId != stableMode.modeId) {
            attributes.preferredDisplayModeId = stableMode.modeId
            attributes.preferredRefreshRate = stableMode.refreshRate
            window.attributes = attributes
        }
    }
}
