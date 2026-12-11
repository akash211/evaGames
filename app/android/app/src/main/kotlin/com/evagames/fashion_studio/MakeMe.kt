package com.evagames.fashion_studio

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.ByteBufferExtractor
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.imagesegmenter.ImageSegmenter
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * "Make me" (ARCHITECTURE 9): measures skin colour, hair colour and hair length on one photo, on the device.
 * The photo is decoded into memory only (<= 1024 px), never written anywhere, and recycled before returning.
 * Only a few numbers go back to Dart.
 */
object MakeMe {
    private const val MAX_SIDE = 1024

    fun analyse(context: Context, uri: Uri): Map<String, Any?> {
        val bmp = decode(context, uri) ?: return mapOf("error" to "unreadable")
        try {
            return measure(context, bmp)
        } finally {
            bmp.recycle()
        }
    }

    private fun decode(context: Context, uri: Uri): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (max(bounds.outWidth, bounds.outHeight) / (sample * 2) >= MAX_SIDE) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample; inPreferredConfig = Bitmap.Config.ARGB_8888 }
        val raw = context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) } ?: return null
        // phone cameras store portraits sideways with an EXIF turn: the face detector needs the face upright
        val degrees = try {
            context.contentResolver.openInputStream(uri)?.use {
                when (ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                    ExifInterface.ORIENTATION_ROTATE_90, ExifInterface.ORIENTATION_TRANSPOSE -> 90
                    ExifInterface.ORIENTATION_ROTATE_180 -> 180
                    ExifInterface.ORIENTATION_ROTATE_270, ExifInterface.ORIENTATION_TRANSVERSE -> 270
                    else -> 0
                }
            } ?: 0
        } catch (e: Exception) { 0 }
        val scale = min(1f, MAX_SIDE.toFloat() / max(raw.width, raw.height))
        if (scale >= 1f && degrees == 0) return raw
        val m = Matrix().apply { postScale(scale, scale); postRotate(degrees.toFloat()) }
        val out = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
        if (out != raw) raw.recycle()
        return out
    }

    /** Faces in [bmp]; when none is found the middle of the photo is tried bigger (a child far from the camera). */
    private fun findFaces(context: Context, bmp: Bitmap): Pair<List<List<com.google.mediapipe.tasks.components.containers.NormalizedLandmark>>, Bitmap?> {
        FaceLandmarker.createFromOptions(
            context,
            FaceLandmarker.FaceLandmarkerOptions.builder()
                .setBaseOptions(BaseOptions.builder().setModelAssetPath("mediapipe/face_landmarker.task").build())
                .setRunningMode(RunningMode.IMAGE)
                .setNumFaces(4)
                .setMinFaceDetectionConfidence(0.3f)
                .setMinFacePresenceConfidence(0.3f)
                .build(),
        ).use { fl ->
            val found = fl.detect(BitmapImageBuilder(bmp).build()).faceLandmarks()
            if (found.isNotEmpty()) return found to null
            // overlapping crops, bigger ones first, each tried on its own
            for (part in floatArrayOf(0.7f, 0.45f, 0.28f)) {
            val side = (min(bmp.width, bmp.height) * part).roundToInt()
            val steps = when {
                part > 0.5f -> floatArrayOf(0.5f, 0.2f, 0.8f)
                part > 0.3f -> floatArrayOf(0.5f, 0f, 0.25f, 0.75f, 1f)
                else -> floatArrayOf(0.5f, 0f, 0.17f, 0.33f, 0.67f, 0.83f, 1f)
            }
            for (f in steps) for (g in steps) {
                val x = ((bmp.width - side) * g).roundToInt(); val y = ((bmp.height - side) * f).roundToInt()
                val crop = Bitmap.createBitmap(bmp, x, y, side, side)
                val faces = fl.detect(BitmapImageBuilder(crop).build()).faceLandmarks()
                // in a crop only the biggest face counts (small false finds at the edges are common there)
                if (faces.isNotEmpty()) return listOf(faces.maxBy { faceArea(it) }) to crop
                crop.recycle()
            }
            }
        }
        return emptyList<List<com.google.mediapipe.tasks.components.containers.NormalizedLandmark>>() to null
    }

    private fun faceArea(lm: List<com.google.mediapipe.tasks.components.containers.NormalizedLandmark>) =
        (lm.maxOf { it.x() } - lm.minOf { it.x() }) * (lm.maxOf { it.y() } - lm.minOf { it.y() })

    private fun measure(context: Context, full: Bitmap): Map<String, Any?> {
        val (faces, crop) = findFaces(context, full)
        if (faces.isEmpty()) return mapOf("error" to "no_face")
        try {
            return measureFace(context, crop ?: full, faces)
        } finally {
            crop?.recycle()
        }
    }

    private fun measureFace(
        context: Context,
        bmp: Bitmap,
        faces: List<List<com.google.mediapipe.tasks.components.containers.NormalizedLandmark>>,
    ): Map<String, Any?> {
        val w = bmp.width
        val h = bmp.height
        val image = BitmapImageBuilder(bmp).build()
        // the biggest face is the child (people in the background are smaller); two faces of about the same size
        // cannot be told apart
        val sorted = faces.sortedByDescending { faceArea(it) }
        if (sorted.size > 1 && faceArea(sorted[1]) > 0.6f * faceArea(sorted[0])) return mapOf("error" to "many_faces")
        val lm = sorted[0]
        val px = IntArray(w * h)
        bmp.getPixels(px, 0, w, 0, 0, w, h)

        // grey-world white balance gains (half strength, so warm light is not over-corrected)
        var sr = 0.0; var sg = 0.0; var sb = 0.0
        for (p in px) { sr += Color.red(p); sg += Color.green(p); sb += Color.blue(p) }
        val grey = (sr + sg + sb) / 3
        fun gain(s: Double) = if (s <= 0) 1.0 else 0.5 + 0.5 * (grey / s)
        val gr = gain(sr); val gg = gain(sg); val gb = gain(sb)
        fun balanced(r: Double, g: Double, b: Double) = Color.rgb(
            (r * gr).roundToInt().coerceIn(0, 255), (g * gg).roundToInt().coerceIn(0, 255), (b * gb).roundToInt().coerceIn(0, 255))

        // skin: patches on both cheeks and the forehead (face mesh landmarks 50, 280, 151)
        var r = 0.0; var g = 0.0; var b = 0.0; var n = 0
        val faceW = (lm.maxOf { it.x() } - lm.minOf { it.x() }) * w
        val rad = max(2, (faceW * 0.04).roundToInt())
        for (i in intArrayOf(50, 280, 151)) {
            val cx = (lm[i].x() * w).roundToInt(); val cy = (lm[i].y() * h).roundToInt()
            for (y in cy - rad..cy + rad) for (x in cx - rad..cx + rad) {
                if (x !in 0 until w || y !in 0 until h) continue
                val p = px[y * w + x]; r += Color.red(p); g += Color.green(p); b += Color.blue(p); n++
            }
        }
        if (n == 0) return mapOf("error" to "no_face")
        val skin = balanced(r / n, g / n, b / n)

        // hair: segmentation mask -> median colour and how far below the face it reaches
        val faceTop = lm.minOf { it.y() } * h
        val faceBottom = lm.maxOf { it.y() } * h
        val mask = ImageSegmenter.createFromOptions(
            context,
            ImageSegmenter.ImageSegmenterOptions.builder()
                .setBaseOptions(BaseOptions.builder().setModelAssetPath("mediapipe/hair_segmenter.tflite").build())
                .setRunningMode(RunningMode.IMAGE)
                .setOutputCategoryMask(true)
                .setOutputConfidenceMasks(false)
                .build(),
        ).use { seg ->
            val res = seg.segment(image)
            val m = res.categoryMask().orElse(null) ?: return@use null
            val buf = ByteBufferExtractor.extract(m)
            Triple(m.width, m.height, ByteArray(buf.remaining()).also { buf.get(it) })
        }
        var hair: Int? = null
        var length = "shoulder"
        if (mask != null) {
            val (mw, mh, bytes) = mask
            val rs = ArrayList<Int>(); val gs = ArrayList<Int>(); val bs = ArrayList<Int>()
            var lowest = -1f
            for (my in 0 until mh) for (mx in 0 until mw) {
                if (bytes[my * mw + mx].toInt() == 0) continue
                val x = min(w - 1, mx * w / mw); val y = min(h - 1, my * h / mh)
                val p = px[y * w + x]; rs.add(Color.red(p)); gs.add(Color.green(p)); bs.add(Color.blue(p))
                lowest = max(lowest, y.toFloat())
            }
            if (rs.size > 50) {
                fun med(l: ArrayList<Int>) = l.sorted()[l.size / 2].toDouble()
                hair = balanced(med(rs), med(gs), med(bs))
                val faceH = max(1f, faceBottom - faceTop)
                val below = (lowest - faceBottom) / faceH
                length = when {
                    below < 0.15f -> "short"
                    below < 1.0f -> "shoulder"
                    else -> "long"
                }
            }
        }
        java.util.Arrays.fill(px, 0)
        return mapOf("skin" to skin, "hair" to hair, "hairLength" to length)
    }
}
