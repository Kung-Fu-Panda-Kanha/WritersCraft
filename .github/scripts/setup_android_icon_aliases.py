#!/usr/bin/env python3
"""
Configures Writer's Craft native Android capabilities during GitHub Actions build:
1. 6 native `<activity-alias>` switchable launcher icons + custom shortcut pinning.
2. Native FileProvider + Android Share Sheet (`shareFile`) for Quote & Author Cards.
3. Native Android Home-Screen Widget (`WritersCraftWidgetProvider`) showing
   Author Name, Today's Words / Goal, Streak, and 1-tap launch into Writer's Craft.
"""
from pathlib import Path
import shutil
import re

ICON_VARIANTS = {
    "gold": "ic_launcher_gold",
    "cyan": "ic_launcher_cyan",
    "rose": "ic_launcher_rose",
    "emerald": "ic_launcher_emerald",
    "solar": "ic_launcher_solar",
    "indigo": "ic_launcher_indigo",
}

def copy_variant_icons():
    res_dir = Path("android/app/src/main/res/mipmap-xxxhdpi")
    res_dir.mkdir(parents=True, exist_ok=True)
    for key, mip_name in ICON_VARIANTS.items():
        src = Path(f"assets/icon/variants/icon_{key}.png")
        if src.exists():
            shutil.copy2(src, res_dir / f"{mip_name}.png")
    print("Copied 6 variant launcher icons into mipmap-xxxhdpi")

def write_xml_resources():
    xml_dir = Path("android/app/src/main/res/xml")
    layout_dir = Path("android/app/src/main/res/layout")
    drawable_dir = Path("android/app/src/main/res/drawable")
    xml_dir.mkdir(parents=True, exist_ok=True)
    layout_dir.mkdir(parents=True, exist_ok=True)
    drawable_dir.mkdir(parents=True, exist_ok=True)

    # FileProvider paths for sharing exported PNG/PDF/EPUB files
    (xml_dir / "wc_file_paths.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<paths xmlns:android="http://schemas.android.com/apk/res/android">
    <files-path name="app_files" path="." />
    <cache-path name="app_cache" path="." />
    <external-files-path name="ext_files" path="." />
    <root-path name="root" path="." />
</paths>
""")

    # Home-Screen Widget rounded obsidian background drawable
    (drawable_dir / "wc_widget_bg.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="135"
        android:startColor="#151926"
        android:endColor="#0A0B0E" />
    <corners android:radius="20dp" />
    <stroke android:width="1dp" android:color="#40D4AF37" />
</shape>
""")

    # Home-Screen Widget layout
    (layout_dir / "writers_craft_widget.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/wc_widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/wc_widget_bg"
    android:orientation="vertical"
    android:padding="14dp"
    android:gravity="center_vertical">

    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="horizontal"
        android:gravity="center_vertical">

        <TextView
            android:id="@+id/wc_widget_title"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:text="Writer's Craft"
            android:textColor="#D4AF37"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/wc_widget_streak"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:text="0d streak"
            android:textColor="#9BA8C7"
            android:textSize="11sp"
            android:textStyle="bold" />
    </LinearLayout>

    <TextView
        android:id="@+id/wc_widget_words"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:text="0 / 1000 words today"
        android:textColor="#FFFFFF"
        android:textSize="16sp"
        android:textStyle="bold" />

    <TextView
        android:id="@+id/wc_widget_sub"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="4dp"
        android:text="Tap to open studio &amp; write"
        android:textColor="#8A94A6"
        android:textSize="11sp" />
</LinearLayout>
""")

    # Home-Screen Widget provider metadata
    (xml_dir / "writers_craft_widget_info.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="220dp"
    android:minHeight="84dp"
    android:targetCellWidth="4"
    android:targetCellHeight="2"
    android:updatePeriodMillis="1800000"
    android:initialLayout="@layout/writers_craft_widget"
    android:resizeMode="horizontal|vertical"
    android:widgetCategory="home_screen" />
""")
    print("Created Android FileProvider and Home-Screen Widget XML resources")

def patch_manifest(pkg: str):
    manifest_path = Path("android/app/src/main/AndroidManifest.xml")
    xml = manifest_path.read_text()
    xml = re.sub(r'android:label="[^"]*"', 'android:label="Writer\'s Craft"', xml)

    # Ensure release APK has full internet access for Craft AI, Live AI & Google Drive Backup
    perms = ""
    if "android.permission.INTERNET" not in xml:
        perms += '    <uses-permission android:name="android.permission.INTERNET"/>\n'
    if "android.permission.ACCESS_NETWORK_STATE" not in xml:
        perms += '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\n'
    if perms:
        xml = xml.replace("<application", perms + "    <application", 1)

    launcher_block = """            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>"""
    if launcher_block not in xml:
        xml = re.sub(
            r"<intent-filter>\s*<action android:name=\"android\.intent\.action\.MAIN\"\s*/>\s*<category android:name=\"android\.intent\.category\.LAUNCHER\"\s*/>\s*</intent-filter>",
            "",
            xml,
            count=1,
        )
    else:
        xml = xml.replace(launcher_block, "", 1)

    extras = []
    for key, mip_name in ICON_VARIANTS.items():
        cls_name = f".Icon{key.capitalize()}"
        enabled = "true" if key == "gold" else "false"
        extras.append(f"""        <activity-alias
            android:name="{cls_name}"
            android:enabled="{enabled}"
            android:exported="true"
            android:icon="@mipmap/{mip_name}"
            android:label="Writer's Craft"
            android:targetActivity=".MainActivity">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>""")

    extras.append(f"""        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="{pkg}.fileprovider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/wc_file_paths" />
        </provider>""")

    extras.append("""        <receiver
            android:name=".WritersCraftWidgetProvider"
            android:exported="true"
            android:label="Writer's Craft Studio">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/writers_craft_widget_info" />
        </receiver>""")

    open_with_filters = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="content" />
                <data android:scheme="file" />
                <data android:mimeType="text/markdown" />
                <data android:mimeType="text/x-markdown" />
                <data android:mimeType="text/plain" />
                <data android:mimeType="application/vnd.openxmlformats-officedocument.wordprocessingml.document" />
                <data android:mimeType="application/epub+zip" />
                <data android:mimeType="text/html" />
                <data android:mimeType="application/rtf" />
                <data android:mimeType="text/rtf" />
                <data android:mimeType="application/json" />
                <data android:mimeType="application/pdf" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="content" />
                <data android:scheme="file" />
                <data android:host="*" />
                <data android:mimeType="*/*" />
                <data android:pathPattern=".*\\.md" />
                <data android:pathPattern=".*\\..*\\.md" />
                <data android:pathPattern=".*\\.markdown" />
                <data android:pathPattern=".*\\.txt" />
                <data android:pathPattern=".*\\..*\\.txt" />
                <data android:pathPattern=".*\\.docx" />
                <data android:pathPattern=".*\\.epub" />
                <data android:pathPattern=".*\\.html" />
                <data android:pathPattern=".*\\.htm" />
                <data android:pathPattern=".*\\.rtf" />
                <data android:pathPattern=".*\\.json" />
                <data android:pathPattern=".*\\.pdf" />
                <data android:pathPattern=".*\\..*\\.pdf" />
                <data android:pathPattern=".*\\.writerscraft" />
                <data android:pathPattern=".*\\..*\\.writerscraft" />
                <data android:pathPattern=".*\\.novelcraft" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/markdown" />
                <data android:mimeType="text/x-markdown" />
                <data android:mimeType="text/plain" />
                <data android:mimeType="application/vnd.openxmlformats-officedocument.wordprocessingml.document" />
                <data android:mimeType="application/epub+zip" />
                <data android:mimeType="text/html" />
                <data android:mimeType="application/rtf" />
                <data android:mimeType="text/rtf" />
                <data android:mimeType="application/json" />
                <data android:mimeType="application/pdf" />
            </intent-filter>
        </activity>"""
    assert "</activity>" in xml
    xml = xml.replace("</activity>", open_with_filters, 1)

    block = "\n".join(extras) + "\n    </application>"
    assert "</application>" in xml
    xml = xml.replace("</application>", block, 1)
    manifest_path.write_text(xml)
    print("Patched AndroidManifest.xml with 6 icon aliases, FileProvider, and Home-Screen Widget")

def patch_kotlin_files() -> str:
    kt_files = list(Path("android/app/src/main/kotlin").rglob("MainActivity.kt"))
    if not kt_files:
        print("Warning: MainActivity.kt not found")
        return "com.novelcraft.app.novelcraft"
    kt_path = kt_files[0]
    original = kt_path.read_text()
    pkg_match = re.search(r"package\s+([\w\.]+)", original)
    pkg = pkg_match.group(1) if pkg_match else "com.novelcraft.app.novelcraft"

    # Write WritersCraftWidgetProvider.kt
    widget_kt = kt_path.parent / "WritersCraftWidgetProvider.kt"
    widget_kt.write_text(f"""package {pkg}

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.app.Activity
import android.os.Build
import android.speech.RecognizerIntent
import android.widget.RemoteViews

class WritersCraftWidgetProvider : AppWidgetProvider() {{
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {{
        for (appWidgetId in appWidgetIds) {{
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }}
    }}

    companion object {{
        private const val PREFS_NAME = "writers_craft_widget_prefs"

        fun saveAndRefresh(
            context: Context,
            authorName: String,
            todayWords: Int,
            dailyGoal: Int,
            streakDays: Int,
            totalWorks: Int
        ) {{
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
                .putString("authorName", authorName)
                .putInt("todayWords", todayWords)
                .putInt("dailyGoal", dailyGoal)
                .putInt("streakDays", streakDays)
                .putInt("totalWorks", totalWorks)
                .apply()

            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, WritersCraftWidgetProvider::class.java)
            )
            for (id in ids) {{
                updateAppWidget(context, mgr, id)
            }}
        }}

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {{
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val author = prefs.getString("authorName", "Writer's Craft") ?: "Writer's Craft"
            val todayWords = prefs.getInt("todayWords", 0)
            val dailyGoal = prefs.getInt("dailyGoal", 1000)
            val streak = prefs.getInt("streakDays", 0)
            val works = prefs.getInt("totalWorks", 0)

            val views = RemoteViews(context.packageName, R.layout.writers_craft_widget)
            views.setTextViewText(R.id.wc_widget_title, "Writer's Craft · $author")
            views.setTextViewText(R.id.wc_widget_streak, "${{streak}}d streak")
            views.setTextViewText(R.id.wc_widget_words, "$todayWords / $dailyGoal words today")
            views.setTextViewText(R.id.wc_widget_sub, "$works works · Tap to write")

            val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent(context, MainActivity::class.java)
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            }} else {{
                PendingIntent.FLAG_UPDATE_CURRENT
            }}
            val pi = PendingIntent.getActivity(context, 0, launchIntent, flags)
            views.setOnClickPendingIntent(R.id.wc_widget_root, pi)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }}
    }}
}}
""")

    # Write MainActivity.kt with setLauncherIcon, pinCustomShortcut, shareFile, updateHomeWidget
    kt_code = f"""package {pkg}

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.app.Activity
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.speech.RecognizerIntent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {{
    private val channelName = "writers_craft/app_icon"
    private var appChannel: MethodChannel? = null
    private var pendingIncomingFilePath: String? = null
    private var pendingVoiceResult: MethodChannel.Result? = null
    private val voiceRequestCode = 9042
    private val aliasMap = mapOf(
        "gold" to "{pkg}.IconGold",
        "cyan" to "{pkg}.IconCyan",
        "rose" to "{pkg}.IconRose",
        "emerald" to "{pkg}.IconEmerald",
        "solar" to "{pkg}.IconSolar",
        "indigo" to "{pkg}.IconIndigo"
    )

    override fun onCreate(savedInstanceState: Bundle?) {{
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent, fromNewIntent = false)
    }}

    override fun onNewIntent(intent: Intent) {{
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, fromNewIntent = true)
    }}

    private fun handleIncomingIntent(intent: Intent?, fromNewIntent: Boolean) {{
        if (intent == null) return
        val action = intent.action ?: return
        var uri: Uri? = null
        var sharedText: String? = null

        when (action) {{
            Intent.ACTION_VIEW -> uri = intent.data
            Intent.ACTION_SEND -> {{
                uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {{
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                }} else {{
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }}
                if (uri == null) {{
                    sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
                }}
            }}
        }}

        var cachedPath: String? = null
        if (uri != null) {{
            cachedPath = copyUriToCache(uri, intent.type)
        }} else if (!sharedText.isNullOrBlank()) {{
            try {{
                val dir = File(cacheDir, "incoming_${{System.currentTimeMillis()}}")
                dir.mkdirs()
                val outFile = File(dir, "Shared Note.md")
                outFile.writeText(sharedText)
                cachedPath = outFile.absolutePath
            }} catch (_: Exception) {{}}
        }}

        if (cachedPath != null) {{
            if (fromNewIntent && appChannel != null) {{
                runOnUiThread {{
                    appChannel?.invokeMethod("onIncomingFile", cachedPath)
                }}
            }} else {{
                pendingIncomingFilePath = cachedPath
            }}
        }}
    }}

    private fun copyUriToCache(uri: Uri, intentMime: String?): String? {{
        return try {{
            var displayName: String? = null
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {{ cursor ->
                if (cursor.moveToFirst()) {{
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) displayName = cursor.getString(idx)
                }}
            }}
            if (displayName.isNullOrBlank()) {{
                displayName = uri.lastPathSegment?.substringAfterLast('/')
            }}
            var safeName = (displayName ?: "Imported Draft.md")
                .replace(Regex("[^A-Za-z0-9._ -]"), "_")
                .trim()
            if (safeName.isEmpty()) safeName = "Imported Draft.md"

            val lower = safeName.lowercase()
            if (!lower.endsWith(".md") && !lower.endsWith(".markdown") &&
                !lower.endsWith(".txt") && !lower.endsWith(".docx") &&
                !lower.endsWith(".epub") && !lower.endsWith(".html") &&
                !lower.endsWith(".htm") && !lower.endsWith(".rtf") &&
                !lower.endsWith(".json") && !lower.endsWith(".pdf") &&
                !lower.endsWith(".writerscraft") && !lower.endsWith(".novelcraft")) {{
                val mime = (contentResolver.getType(uri) ?: intentMime ?: "").lowercase()
                safeName += when {{
                    mime.contains("markdown") -> ".md"
                    mime.contains("wordprocessingml") -> ".docx"
                    mime.contains("epub") -> ".epub"
                    mime.contains("html") -> ".html"
                    mime.contains("rtf") -> ".rtf"
                    mime.contains("json") -> ".json"
                    mime.contains("pdf") -> ".pdf"
                    else -> ".txt"
                }}
            }}

            val dir = File(cacheDir, "incoming_${{System.currentTimeMillis()}}")
            dir.mkdirs()
            val outFile = File(dir, safeName)
            contentResolver.openInputStream(uri)?.use {{ input ->
                FileOutputStream(outFile).use {{ output ->
                    input.copyTo(output)
                }}
            }} ?: return null
            outFile.absolutePath
        }} catch (_: Exception) {{
            null
        }}
    }}

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        appChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        appChannel!!.setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "setLauncherIcon" -> {{
                        val iconId = call.argument<String>("iconId") ?: "gold"
                        val targetAlias = aliasMap[iconId] ?: aliasMap["gold"]!!
                        try {{
                            val pm = applicationContext.packageManager
                            for ((_, aliasName) in aliasMap) {{
                                val state = if (aliasName == targetAlias) {{
                                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                                }} else {{
                                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                                }}
                                pm.setComponentEnabledSetting(
                                    ComponentName(applicationContext, aliasName),
                                    state,
                                    PackageManager.DONT_KILL_APP
                                )
                            }}
                            result.success(true)
                        }} catch (e: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "pinCustomShortcut" -> {{
                        val imagePath = call.argument<String>("imagePath")
                        val label = call.argument<String>("label") ?: "Writer's Craft"
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && imagePath != null) {{
                            try {{
                                val file = File(imagePath)
                                if (!file.exists()) {{
                                    result.success(false)
                                    return@setMethodCallHandler
                                }}
                                val bmp = BitmapFactory.decodeFile(file.absolutePath)
                                val sm = getSystemService(ShortcutManager::class.java)
                                if (sm != null && sm.isRequestPinShortcutSupported && bmp != null) {{
                                    val launchIntent = Intent(this, MainActivity::class.java).apply {{
                                        action = Intent.ACTION_MAIN
                                        addCategory(Intent.CATEGORY_LAUNCHER)
                                    }}
                                    val shortcut = ShortcutInfo.Builder(this, "wc_custom_${{System.currentTimeMillis()}}")
                                        .setShortLabel(label)
                                        .setLongLabel(label)
                                        .setIcon(Icon.createWithBitmap(bmp))
                                        .setIntent(launchIntent)
                                        .build()
                                    sm.requestPinShortcut(shortcut, null)
                                    result.success(true)
                                }} else {{
                                    result.success(false)
                                }}
                            }} catch (e: Exception) {{
                                result.success(false)
                            }}
                        }} else {{
                            result.success(false)
                        }}
                    }}
                    "shareFile" -> {{
                        val filePath = call.argument<String>("filePath")
                        val text = call.argument<String>("text") ?: ""
                        if (filePath != null) {{
                            try {{
                                val file = File(filePath)
                                if (!file.exists()) {{
                                    result.success(false)
                                    return@setMethodCallHandler
                                }}
                                val uri = FileProvider.getUriForFile(
                                    this,
                                    "{pkg}.fileprovider",
                                    file
                                )
                                val mime = when {{
                                    filePath.endsWith(".png", true) -> "image/png"
                                    filePath.endsWith(".jpg", true) -> "image/jpeg"
                                    filePath.endsWith(".pdf", true) -> "application/pdf"
                                    else -> "*/*"
                                }}
                                val intent = Intent(Intent.ACTION_SEND).apply {{
                                    type = mime
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    if (text.isNotEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }}
                                startActivity(Intent.createChooser(intent, "Share via"))
                                result.success(true)
                            }} catch (e: Exception) {{
                                result.success(false)
                            }}
                        }} else {{
                            result.success(false)
                        }}
                    }}
                    "updateHomeWidget" -> {{
                        try {{
                            val authorName = call.argument<String>("authorName") ?: "Writer's Craft"
                            val todayWords = call.argument<Int>("todayWords") ?: 0
                            val dailyGoal = call.argument<Int>("dailyGoal") ?: 1000
                            val streakDays = call.argument<Int>("streakDays") ?: 0
                            val totalWorks = call.argument<Int>("totalWorks") ?: 0
                            WritersCraftWidgetProvider.saveAndRefresh(
                                applicationContext,
                                authorName,
                                todayWords,
                                dailyGoal,
                                streakDays,
                                totalWorks
                            )
                            result.success(true)
                        }} catch (e: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "startVoiceDictation" -> {{
                        try {{
                            pendingVoiceResult = result
                            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {{
                                putExtra(
                                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
                                )
                                putExtra(RecognizerIntent.EXTRA_PROMPT, "Speak your verse or scene...")
                            }}
                            startActivityForResult(intent, voiceRequestCode)
                        }} catch (e: Exception) {{
                            pendingVoiceResult = null
                            result.success(null)
                        }}
                    }}
                    "getInitialIncomingFile" -> {{
                        val path = pendingIncomingFilePath
                        pendingIncomingFilePath = null
                        result.success(path)
                    }}
                    "renderPdfPages" -> {{
                        val pdfPath = call.argument<String>("pdfPath")
                        val outputDir = call.argument<String>("outputDir")
                        val maxPages = call.argument<Int>("maxPages") ?: 15
                        if (pdfPath == null || outputDir == null) {{
                            result.success(emptyList<String>())
                            return@setMethodCallHandler
                        }}
                        Thread {{
                            val paths = mutableListOf<String>()
                            try {{
                                val outFolder = File(outputDir)
                                outFolder.mkdirs()
                                val pfd = ParcelFileDescriptor.open(File(pdfPath), ParcelFileDescriptor.MODE_READ_ONLY)
                                val renderer = PdfRenderer(pfd)
                                val count = minOf(renderer.pageCount, maxPages)
                                for (idx in 0 until count) {{
                                    val page = renderer.openPage(idx)
                                    val scale = if (page.width > 0) (1080f / page.width.toFloat()).coerceIn(1f, 2f) else 1.5f
                                    val w = (page.width * scale).toInt().coerceAtLeast(1)
                                    val h = (page.height * scale).toInt().coerceAtLeast(1)
                                    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                                    val canvas = Canvas(bmp)
                                    canvas.drawColor(Color.WHITE)
                                    page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                    page.close()
                                    val outFile = File(outFolder, "pdf_page_${{idx + 1}}.png")
                                    FileOutputStream(outFile).use {{ fos ->
                                        bmp.compress(Bitmap.CompressFormat.PNG, 92, fos)
                                    }}
                                    bmp.recycle()
                                    paths.add(outFile.absolutePath)
                                }}
                                renderer.close()
                                pfd.close()
                            }} catch (_: Exception) {{}}
                            runOnUiThread {{
                                result.success(paths)
                            }}
                        }}.start()
                    }}
                    else -> result.notImplemented()
                }}
            }}
    }}

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {{
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == voiceRequestCode && pendingVoiceResult != null) {{
            val cb = pendingVoiceResult
            pendingVoiceResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {{
                val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                cb?.success(matches?.firstOrNull())
            }} else {{
                cb?.success(null)
            }}
        }}
    }}
}}
"""
    kt_path.write_text(kt_code)
    print(f"Patched {kt_path} and created WritersCraftWidgetProvider.kt")
    return pkg

if __name__ == "__main__":
    copy_variant_icons()
    write_xml_resources()
    pkg = patch_kotlin_files()
    patch_manifest(pkg)
