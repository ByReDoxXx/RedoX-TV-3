package com.redoxtv.redox_tv

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build

/**
 * "İzlemeye devam et" rafı, TV ana ekranı (Lumina TV) için. Yalnız o uygulama
 * okuyabilir: paket adı ve imza sertifikası birlikte denetlenir. Veriyi Dart
 * yazar (ContinueShare); uygulama kapalıyken de okunur.
 */
class ContinueProvider : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor {
        val ctx = context ?: return MatrixCursor(COLUMNS)
        if (!trusted(ctx)) throw SecurityException("izin yok")
        return MatrixCursor(COLUMNS).apply { addRow(arrayOf(read(ctx))) }
    }

    private fun trusted(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return false
        // callingPackage çağıranın uid'iyle sistemce doğrulanır.
        if (callingPackage != READER) return false
        return ctx.packageManager.hasSigningCertificate(READER, CERT, PackageManager.CERT_INPUT_SHA256)
    }

    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, s: String?, a: Array<String>?) = 0
    override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0

    companion object {
        private const val READER = "dev.lumina.tv"
        private val COLUMNS = arrayOf("json")
        private val CERT = "ac7ab498af112adcd7de562d58a1da6d637f8fc13ab6c15e093092055c5d4cf9"
            .chunked(2).map { it.toInt(16).toByte() }.toByteArray()

        private fun store(ctx: Context) = ctx.getSharedPreferences("ana_ekran", Context.MODE_PRIVATE)

        fun read(ctx: Context): String = store(ctx).getString("devam", null) ?: "[]"

        fun write(ctx: Context, json: String) {
            if (read(ctx) == json) return
            store(ctx).edit().putString("devam", json).apply()
            ctx.contentResolver.notifyChange(Uri.parse("content://${ctx.packageName}.devam/liste"), null)
        }
    }
}
