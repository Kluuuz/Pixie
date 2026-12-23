package com.example.prototype

import android.content.ContentResolver
import android.graphics.BitmapFactory
import android.media.ThumbnailUtils
import android.net.Uri
import java.io.ByteArrayOutputStream

object PlaylistCover {
    fun read(resolver: ContentResolver, uri: Uri): ByteArray {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
        val edge = maxOf(options.outWidth, options.outHeight)
        require(options.outWidth > 0 && options.outHeight > 0)
        while (edge / options.inSampleSize.coerceAtLeast(1) > 512) {
            options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
        }
        options.inJustDecodeBounds = false
        val source = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, options)
        } ?: error("Unreadable image")
        val square = ThumbnailUtils.extractThumbnail(source, 160, 160,
            ThumbnailUtils.OPTIONS_RECYCLE_INPUT)
        return try {
            ByteArrayOutputStream().use {
                check(square.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, it))
                it.toByteArray()
            }
        } finally {
            square.recycle()
        }
    }
}
