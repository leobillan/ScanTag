package com.leobillan.actionvisionlidar

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.TextView
import com.google.android.material.color.DynamicColors

enum class DeviceSkin(val label: String) {
    AUTO("Auto (Detect Device)"),
    SAMSUNG_ONE_UI("Samsung One UI"),
    PIXEL_MATERIAL_YOU("Google Pixel Material You"),
    HYPEROS_LIQUID_GLASS("Xiaomi HyperOS Liquid Glass")
}

object ThemeAdapter {

    fun detectSkin(context: Context, override: String = "AUTO"): DeviceSkin {
        if (override != "AUTO") {
            return runCatching { DeviceSkin.valueOf(override) }.getOrDefault(DeviceSkin.SAMSUNG_ONE_UI)
        }
        val mfg = Build.MANUFACTURER.lowercase()
        val brand = Build.BRAND.lowercase()
        return when {
            mfg.contains("google") || brand.contains("google") -> DeviceSkin.PIXEL_MATERIAL_YOU
            mfg.contains("xiaomi") || mfg.contains("redmi") || mfg.contains("poco") || isHyperOS() -> DeviceSkin.HYPEROS_LIQUID_GLASS
            else -> DeviceSkin.SAMSUNG_ONE_UI
        }
    }

    private fun isHyperOS(): Boolean {
        return try {
            val c = Class.forName("android.os.SystemProperties")
            val get = c.getMethod("get", String::class.java)
            val miui = get.invoke(null, "ro.miui.ui.version.name") as? String ?: ""
            val hyper = get.invoke(null, "ro.mi.os.version.name") as? String ?: ""
            miui.isNotEmpty() || hyper.isNotEmpty()
        } catch (_: Throwable) {
            false
        }
    }

    fun applyBeforeSetContentView(activity: Activity, skin: DeviceSkin) {
        if (skin == DeviceSkin.PIXEL_MATERIAL_YOU) {
            DynamicColors.applyToActivityIfAvailable(activity)
        }
    }

    fun styleRootAndCards(activity: Activity, skin: DeviceSkin, subtitleView: TextView?) {
        val density = activity.resources.displayMetrics.density
        val root = activity.findViewById<ViewGroup>(android.R.id.content).getChildAt(0) ?: return

        when (skin) {
            DeviceSkin.PIXEL_MATERIAL_YOU -> {
                val bg = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    activity.getColor(android.R.color.system_neutral1_900)
                } else Color.parseColor("#111318")
                val cardBg = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    activity.getColor(android.R.color.system_neutral1_800)
                } else Color.parseColor("#1E222A")
                val accent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    activity.getColor(android.R.color.system_accent1_200)
                } else Color.parseColor("#A8C7FA")

                root.setBackgroundColor(bg)
                subtitleView?.text = "Pixel Material You • Dynamic 3D scan"
                subtitleView?.setTextColor(accent)
                restyleCards(root, cardBg, Color.TRANSPARENT, 28f * density, 0)
            }
            DeviceSkin.HYPEROS_LIQUID_GLASS -> {
                root.setBackgroundColor(Color.parseColor("#060A12"))
                subtitleView?.text = "HyperOS Liquid Glass • 3D room & price"
                subtitleView?.setTextColor(Color.parseColor("#7CE8FF"))
                // Frosted translucent glass surface + crisp specular rim
                restyleCards(root, Color.parseColor("#AA182030"), Color.parseColor("#44FFFFFF"), 26f * density, (1.2f * density).toInt())
            }
            else -> {
                root.setBackgroundColor(Color.BLACK)
                subtitleView?.text = "One UI • 3D room scan & price halo"
                restyleCards(root, Color.parseColor("#17171A"), Color.TRANSPARENT, 26f * density, 0)
            }
        }
    }

    private fun restyleCards(view: View, fill: Int, strokeColor: Int, radiusPx: Float, strokePx: Int) {
        if (view is LinearLayout && view.background != null && view.paddingTop >= 20) {
            val gd = GradientDrawable().apply {
                setColor(fill)
                cornerRadius = radiusPx
                if (strokePx > 0) setStroke(strokePx, strokeColor)
            }
            view.background = gd
        }
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                restyleCards(view.getChildAt(i), fill, strokeColor, radiusPx, strokePx)
            }
        }
    }
}
