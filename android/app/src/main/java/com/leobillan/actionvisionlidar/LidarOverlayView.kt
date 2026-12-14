package com.leobillan.actionvisionlidar

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.util.AttributeSet
import android.view.MotionEvent
import android.view.View
import kotlin.math.sin

data class YoloDetection(
    val label: String,
    val confidence: Float,
    val boxNorm: RectF,
    val distanceMeters: Float
)

class LidarOverlayView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null
) : View(context, attrs) {

    private var lidarBitmap: Bitmap? = null
    private var detections: List<YoloDetection> = emptyList()
    private var cloudTags: List<CloudPriceTag> = emptyList()
    private var centerDistMeters: Float = 0f
    var bloomTvMode: Boolean = false
    var onPriceTagTapped: ((CloudPriceTag) -> Unit)? = null

    private var trackedTvRect: RectF? = null
    private val tvBloomPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
        maskFilter = BlurMaskFilter(55f, BlurMaskFilter.Blur.NORMAL)
    }
    private val tvScreenPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
    }

    private val hitRects = ArrayList<Pair<RectF, CloudPriceTag>>()
    private var animPhase = 0f

    private val boxPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 3.5f
        color = Color.parseColor("#8800C6FF")
    }
    // ColorOS-style soft luminous outer halo
    private val haloGlowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 18f
        color = Color.parseColor("#6600E5FF")
        maskFilter = BlurMaskFilter(22f, BlurMaskFilter.Blur.NORMAL)
    }
    private val haloCorePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 4.5f
        color = Color.parseColor("#FF5CE1E6")
    }
    private val glarePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
    }
    private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
        color = Color.parseColor("#DD17171A")
    }
    private val priceFillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
        color = Color.parseColor("#EE141824")
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 31f
        isFakeBoldText = true
    }

    init {
        setLayerType(LAYER_TYPE_SOFTWARE, null)
    }

    fun updateFrame(bmp: Bitmap?, dets: List<YoloDetection>, centerMeters: Float) {
        lidarBitmap = bmp
        detections = dets
        centerDistMeters = centerMeters
        postInvalidate()
    }

    fun updateCloudTags(tags: List<CloudPriceTag>) {
        cloudTags = tags
        postInvalidate()
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_UP) {
            for ((rect, tag) in hitRects) {
                if (rect.contains(event.x, event.y)) {
                    onPriceTagTapped?.invoke(tag)
                    return true
                }
            }
        }
        return cloudTags.isNotEmpty()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        animPhase += 0.08f
        val bmp = lidarBitmap
        if (bmp != null) {
            canvas.drawBitmap(bmp, null, Rect(0, 0, width, height), null)
        }
        if (width > 0 && height > 0 && centerDistMeters > 0f) {
            val cx = width * 0.5f
            val cy = height * 0.5f
            canvas.drawLine(cx - 16f, cy, cx + 16f, cy, boxPaint)
            canvas.drawLine(cx, cy - 16f, cx, cy + 16f, boxPaint)
            val distTxt = String.format("%.2fm", centerDistMeters)
            val tw = textPaint.measureText(distTxt)
            canvas.drawRoundRect(cx - tw * 0.5f - 12f, cy + 22f, cx + tw * 0.5f + 12f, cy + 60f, 14f, 14f, bgPaint)
            canvas.drawText(distTxt, cx - tw * 0.5f, cy + 50f, textPaint)
        }

        // Bloom TV AR Mode: detect TV/Monitor and overlay live tracked video + ambient color bloom
        if (bloomTvMode && width > 0 && height > 0) {
            val tvDet = detections.firstOrNull { it.label == "tv" || it.label == "monitor" || it.label == "laptop" }
            if (tvDet != null) {
                val target = RectF(
                    tvDet.boxNorm.left * width,
                    tvDet.boxNorm.top * height,
                    tvDet.boxNorm.right * width,
                    tvDet.boxNorm.bottom * height
                )
                val cur = trackedTvRect
                trackedTvRect = if (cur == null) target else RectF(
                    cur.left * 0.65f + target.left * 0.35f,
                    cur.top * 0.65f + target.top * 0.35f,
                    cur.right * 0.65f + target.right * 0.35f,
                    cur.bottom * 0.65f + target.bottom * 0.35f
                )
            }
            val tvBox = trackedTvRect
            if (tvBox != null) {
                val rCol = (130 + 110 * sin(animPhase * 0.9)).toInt().coerceIn(0, 255)
                val gCol = (140 + 100 * sin(animPhase * 1.1 + 2.0)).toInt().coerceIn(0, 255)
                val bCol = (200 + 55 * kotlin.math.cos(animPhase * 0.7)).toInt().coerceIn(0, 255)

                // Ambient Bloom projected around the tracked TV
                val bloomRect = RectF(tvBox.left - 36f, tvBox.top - 36f, tvBox.right + 36f, tvBox.bottom + 36f)
                tvBloomPaint.color = Color.argb(175, rCol, gCol, bCol)
                canvas.drawRoundRect(bloomRect, 34f, 34f, tvBloomPaint)

                // Live animated video content inside the tracked TV frame
                tvScreenPaint.shader = LinearGradient(
                    tvBox.left, tvBox.top, tvBox.right, tvBox.bottom,
                    intArrayOf(Color.rgb(rCol, gCol / 2, bCol), Color.rgb(20, gCol, bCol), Color.rgb(rCol / 2, 40, bCol)),
                    null, Shader.TileMode.CLAMP
                )
                canvas.drawRoundRect(tvBox, 18f, 18f, tvScreenPaint)
                tvScreenPaint.shader = null

                // Animated cinema wave inside the TV
                val waveCx = tvBox.left + tvBox.width() * (0.5f + 0.3f * sin(animPhase))
                val waveCy = tvBox.centerY()
                haloGlowPaint.color = Color.argb(190, 255, 255, 255)
                canvas.drawCircle(waveCx, waveCy, tvBox.height() * 0.22f, haloGlowPaint)
                canvas.drawRoundRect(tvBox, 18f, 18f, haloCorePaint)

                val label = "✦ Bloom TV AR • Tracked"
                val tw = textPaint.measureText(label)
                canvas.drawRoundRect(tvBox.left, (tvBox.top - 48f).coerceAtLeast(8f), tvBox.left + tw + 28f, (tvBox.top - 4f).coerceAtLeast(52f), 20f, 20f, bgPaint)
                canvas.drawText(label, tvBox.left + 14f, (tvBox.top - 16f).coerceAtLeast(40f), textPaint)
            } else {
                val hint = "Point camera at your TV for Bloom TV AR"
                val tw = textPaint.measureText(hint)
                val hx = (width - tw) * 0.5f
                val hy = height * 0.5f
                canvas.drawRoundRect(hx - 20f, hy - 36f, hx + tw + 20f, hy + 18f, 24f, 24f, bgPaint)
                canvas.drawText(hint, hx, hy, textPaint)
            }
            postInvalidateDelayed(35)
            return
        }

        // Draw ColorOS-style Luminous Halo + Instant Price Glare around valuable objects
        hitRects.clear()
        val activeTags = if (cloudTags.isNotEmpty()) cloudTags else CloudAiAnalyzer.analyzeWithOpenSource(detections)
        val pulse = 0.85f + 0.15f * sin(animPhase)

        for (tag in activeTags) {
            val left = tag.boxNorm.left * width
            val top = tag.boxNorm.top * height
            val right = tag.boxNorm.right * width
            val bottom = tag.boxNorm.bottom * height
            val boxRect = RectF(left, top, right, bottom)

            // ColorOS luminous halo
            haloGlowPaint.alpha = (130 * pulse).toInt()
            canvas.drawRoundRect(boxRect, 28f, 28f, haloGlowPaint)
            canvas.drawRoundRect(boxRect, 28f, 28f, haloCorePaint)

            // Instant sleek price pill with subtle glare highlight (not sketchy)
            val pillText = "${tag.name} • ${tag.priceText}"
            val tw = textPaint.measureText(pillText)
            val px = ((left + right) * 0.5f - tw * 0.5f - 18f).coerceIn(12f, (width - tw - 48f).coerceAtLeast(12f))
            val py = (top - 54f).coerceAtLeast(12f)
            val pillRect = RectF(px, py, px + tw + 36f, py + 46f)

            canvas.drawRoundRect(pillRect, 23f, 23f, priceFillPaint)
            // Soft glare sweep across the pill
            val gx = px + ((animPhase * 45f) % (pillRect.width() + 60f)) - 30f
            glarePaint.shader = LinearGradient(
                gx - 25f, py, gx + 25f, py + 46f,
                intArrayOf(Color.TRANSPARENT, Color.parseColor("#44FFFFFF"), Color.TRANSPARENT),
                null, Shader.TileMode.CLAMP
            )
            canvas.drawRoundRect(pillRect, 23f, 23f, glarePaint)
            canvas.drawRoundRect(pillRect, 23f, 23f, haloCorePaint)
            canvas.drawText(pillText, px + 18f, py + 33f, textPaint)

            hitRects.add(Pair(boxRect, tag))
            hitRects.add(Pair(pillRect, tag))
        }

        if (activeTags.isNotEmpty()) {
            postInvalidateDelayed(45)
        }
    }
}
