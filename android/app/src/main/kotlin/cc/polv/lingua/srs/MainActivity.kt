package cc.polv.lingua.srs

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InputMethodManager
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    /** The answer to the folder picker that is open, if any. */
    private var pendingPick: MethodChannel.Result? = null
    private val backupIo = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A folder for automatic backups (#356), picked once through the
        // Storage Access Framework. Its access is kept across restarts, so
        // the app can save a backup there later without asking.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingua/backup_folder")
            .setMethodCallHandler { call, result -> onBackupFolderCall(call, result) }
        // The Markdown editor's WebView only takes native focus from a touch
        // on it, and without native focus a JavaScript focus() opens no
        // keyboard. After a tap on the editor's placeholder (or Edit), the
        // app asks for focus here instead.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingua/markdown_editor")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "focus" -> {
                        val title = call.argument<String>("title")
                        val script = call.argument<String>("script")
                        val webView = title?.let { findWebView(window.decorView, it) }
                        if (webView == null) {
                            result.success(false)
                        } else {
                            webView.requestFocus()
                            if (script != null) webView.evaluateJavascript(script, null)
                            // After the page has focused the textarea, so the
                            // keyboard opens for it.
                            webView.post {
                                val imm = getSystemService(Context.INPUT_METHOD_SERVICE)
                                    as InputMethodManager
                                imm.showSoftInput(webView, InputMethodManager.SHOW_IMPLICIT)
                            }
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun onBackupFolderCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "pick") {
            pendingPick?.error("cancelled", "Another folder was asked for.", null)
            pendingPick = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
            startActivityForResult(intent, PICK_BACKUP_FOLDER)
            return
        }
        val tree = call.argument<String>("uri")?.let(Uri::parse)
        if (tree == null) {
            result.error("bad_args", "No folder given.", null)
            return
        }
        if (call.method == "release") {
            try {
                contentResolver.releasePersistableUriPermission(
                    tree,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: SecurityException) {
                // Already gone.
            }
            result.success(null)
            return
        }
        // Files are read and written off the main thread.
        backupIo.execute {
            try {
                val answer: Any? = when (call.method) {
                    "list" -> children(tree).keys.toList()
                    "write" -> {
                        val name = call.argument<String>("name")!!
                        val content = call.argument<String>("content")!!
                        val file = children(tree)[name] ?: DocumentsContract.createDocument(
                            contentResolver,
                            folderDocument(tree),
                            "application/json",
                            name
                        ) ?: throw IllegalStateException("Could not create $name.")
                        contentResolver.openOutputStream(file, "wt")!!.use {
                            it.write(content.toByteArray(Charsets.UTF_8))
                        }
                        null
                    }
                    "delete" -> {
                        val name = call.argument<String>("name")!!
                        children(tree)[name]?.let {
                            DocumentsContract.deleteDocument(contentResolver, it)
                        }
                        null
                    }
                    else -> {
                        mainHandler.post { result.notImplemented() }
                        return@execute
                    }
                }
                mainHandler.post { result.success(answer) }
            } catch (error: Exception) {
                mainHandler.post {
                    result.error("io", error.message ?: error.toString(), null)
                }
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_BACKUP_FOLDER) return
        val result = pendingPick ?: return
        pendingPick = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            result.success(null)
            return
        }
        try {
            contentResolver.takePersistableUriPermission(
                tree,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
            result.success(mapOf("uri" to tree.toString(), "name" to folderName(tree)))
        } catch (error: Exception) {
            result.error("io", error.message ?: error.toString(), null)
        }
    }

    /** The document of the picked folder itself, which files are made in. */
    private fun folderDocument(tree: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    /** The folder's name as the file manager shows it. */
    private fun folderName(tree: Uri): String {
        contentResolver.query(
            folderDocument(tree),
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null
        )?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0)?.let { return it }
        }
        return DocumentsContract.getTreeDocumentId(tree).substringAfterLast(':')
    }

    /** The files in the folder, by name. */
    private fun children(tree: Uri): Map<String, Uri> {
        val listing = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree)
        )
        val files = mutableMapOf<String, Uri>()
        contentResolver.query(
            listing,
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME
            ),
            null, null, null
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val name = cursor.getString(1) ?: continue
                files[name] = DocumentsContract.buildDocumentUriUsingTree(tree, cursor.getString(0))
            }
        } ?: throw IllegalStateException("The backup folder cannot be read.")
        return files
    }

    /** The WebView showing a page titled [title]: one editor's own page. */
    private fun findWebView(view: View, title: String): WebView? {
        if (view is WebView) return if (view.title == title) view else null
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                findWebView(view.getChildAt(i), title)?.let { return it }
            }
        }
        return null
    }

    private companion object {
        const val PICK_BACKUP_FOLDER = 4356
    }
}
