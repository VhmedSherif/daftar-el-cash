package com.daftarelcash.v2.daftar_el_cash

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.content.Intent
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject

class LegacyExtractorService : AccessibilityService() {

    companion object {
        private const val PREFS = "daftar_extractor"
        private const val KEY_FRAMES = "frames_json"
        const val LEGACY_PACKAGE = "com.daftarelcash.app.daftar_el_cash"
        private const val MAX_FRAMES = 300

        @Volatile
        var autoSessionActive: Boolean = false

        @Volatile
        var targetDays: Int = 6

        fun startAutoSession(ctx: Context, days: Int = 6) {
            ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_FRAMES, "[]")
                .apply()
            targetDays = days.coerceIn(1, 30)
            autoSessionActive = true
        }

        fun readStoredFrames(ctx: Context): String {
            return ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_FRAMES, "[]") ?: "[]"
        }

        fun clearStoredFrames(ctx: Context) {
            ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .remove(KEY_FRAMES)
                .apply()
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val capturedFrames = ArrayList<JSONObject>()
    private var unsavedCount: Int = 0
    private var lastSavedSnapshotHash: Int = 0
    private var phase: Int = 0
    private var daysScanned: Int = 0
    private var scrollSteps: Int = 0
    private var lastMotionSig: String = ""
    private val expandedCustomers = HashSet<String>()
    private var loopRunning: Boolean = false

    private val months = listOf(
        "يناير", "فبراير", "مارس", "أبريل", "ابريل", "مايو", "يونيو",
        "يوليو", "أغسطس", "اغسطس", "سبتمبر", "أكتوبر", "اكتوبر", "نوفمبر", "ديسمبر"
    )
    private val weekdays = listOf(
        "السبت", "الأحد", "الاحد", "الإثنين", "الاثنين",
        "الثلاثاء", "الأربعاء", "الاربعاء", "الخميس", "الجمعة"
    )

    private fun isTargetOldApp(pkg: String?): Boolean {
        if (pkg.isNullOrBlank()) return false
        if (pkg == applicationContext.packageName) return false
        return pkg == LEGACY_PACKAGE
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        Toast.makeText(applicationContext, "تم تفعيل خدمة سحب البيانات القديمة", Toast.LENGTH_SHORT).show()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Security guard: never inspect or store any screen nodes outside an active migration session
        if (!autoSessionActive) return

        val root = rootInActiveWindow ?: return
        try {
            val pkg = root.packageName?.toString()
            if (!isTargetOldApp(pkg)) return

            captureSnapshot(root)
            if (autoSessionActive && !loopRunning) {
                beginAutoLoop()
            }
        } finally {
            recycleNodeCompat(root)
        }
    }

    override fun onInterrupt() {
        autoSessionActive = false
        loopRunning = false
        handler.removeCallbacks(tickRunnable)
        persistFrames()
    }

    override fun onDestroy() {
        handler.removeCallbacks(tickRunnable)
        super.onDestroy()
    }

    private fun recycleNodeCompat(node: AccessibilityNodeInfo?) {
        if (node == null) return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            @Suppress("DEPRECATION")
            try {
                node.recycle()
            } catch (_: IllegalStateException) {
            }
        }
    }

    private fun beginAutoLoop() {
        loopRunning = true
        phase = 0
        daysScanned = 0
        scrollSteps = 0
        lastMotionSig = ""
        expandedCustomers.clear()
        capturedFrames.clear()
        unsavedCount = 0
        Toast.makeText(applicationContext, "جاري سحب معاملات وأرصدة النسخة القديمة...", Toast.LENGTH_SHORT).show()
        handler.postDelayed(tickRunnable, 1300L)
    }

    private val tickRunnable = object : Runnable {
        override fun run() {
            if (!autoSessionActive) {
                loopRunning = false
                return
            }
            val root = rootInActiveWindow
            if (root == null) {
                handler.postDelayed(this, 600L)
                return
            }

            try {
                val pkg = root.packageName?.toString()
                if (!isTargetOldApp(pkg)) {
                    handler.postDelayed(this, 600L)
                    return
                }

                val dm = resources.displayMetrics
                val sw = dm.widthPixels
                val sh = dm.heightPixels
                val curSig = captureSnapshot(root)

                when (phase) {
                    0 -> {
                        phase = 1
                        scrollSteps = 0
                        lastMotionSig = ""
                        handler.postDelayed(this, 450L)
                    }
                    1 -> {
                        if (scrollSteps >= 1 && (curSig == lastMotionSig || scrollSteps >= 12)) {
                            daysScanned++
                            phase = if (daysScanned < targetDays) 2 else 3
                            scrollSteps = 0
                            lastMotionSig = ""
                            handler.postDelayed(this, 500L)
                        } else {
                            lastMotionSig = curSig
                            scrollSteps++
                            scrollScreen(root, forward = true, sw = sw, sh = sh)
                            handler.postDelayed(this, 750L)
                        }
                    }
                    2 -> {
                        val headerNode = findDayHeaderNode(root, sh)
                        if (headerNode != null) {
                            val dr = Rect()
                            headerNode.getBoundsInScreen(dr)
                            val prevBtn = findPrevDayButton(root, dr)
                            if (prevBtn != null) {
                                clickNodeOrBounds(prevBtn)
                                recycleNodeCompat(prevBtn)
                            } else {
                                tapScreen(sw * 0.88f, dr.centerY().toFloat())
                            }
                            recycleNodeCompat(headerNode)
                            phase = 1
                            scrollSteps = 0
                            lastMotionSig = ""
                            handler.postDelayed(this, 800L)
                        } else if (scrollSteps < 10) {
                            scrollSteps++
                            scrollScreen(root, forward = false, sw = sw, sh = sh)
                            handler.postDelayed(this, 650L)
                        } else {
                            phase = 3
                            scrollSteps = 0
                            handler.postDelayed(this, 500L)
                        }
                    }
                    3 -> {
                        val debtsTab = findNodeByPredicate(root) { label, r ->
                            r.centerY() > sh * 0.78 && (label.contains("الآجل") || label.contains("الديون") || label.contains("عملاء"))
                        }
                        if (debtsTab != null) {
                            clickNodeOrBounds(debtsTab)
                            recycleNodeCompat(debtsTab)
                        } else {
                            tapScreen(sw * 0.50f, sh * 0.94f)
                        }
                        phase = 4
                        scrollSteps = 0
                        lastMotionSig = ""
                        handler.postDelayed(this, 900L)
                    }
                    4 -> {
                        captureSnapshot(root)
                        val allFilter = findNodeByPredicate(root) { label, r ->
                            r.centerY() < sh * 0.45 && label.trim() == "الكل"
                        }
                        if (allFilter != null) {
                            clickNodeOrBounds(allFilter)
                            recycleNodeCompat(allFilter)
                        }
                        phase = 5
                        scrollSteps = 0
                        lastMotionSig = ""
                        handler.postDelayed(this, 800L)
                    }
                    5 -> {
                        if (tryExpandOneHistoryOnScreen(root)) {
                            handler.postDelayed(this, 650L)
                        } else if (scrollSteps >= 1 && (curSig == lastMotionSig || scrollSteps >= 22)) {
                            phase = 6
                            handler.postDelayed(this, 450L)
                        } else {
                            lastMotionSig = curSig
                            scrollSteps++
                            scrollScreen(root, forward = true, sw = sw, sh = sh)
                            handler.postDelayed(this, 800L)
                        }
                    }
                    6 -> {
                        autoSessionActive = false
                        loopRunning = false
                        persistFrames()
                        Toast.makeText(applicationContext, "اكتمل السحب! جاري العودة لدفتر الكاش...", Toast.LENGTH_SHORT).show()
                        val backIntent = packageManager.getLaunchIntentForPackage(applicationContext.packageName)
                        if (backIntent != null) {
                            backIntent.addFlags(
                                Intent.FLAG_ACTIVITY_NEW_TASK or
                                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                                    Intent.FLAG_ACTIVITY_CLEAR_TOP
                            )
                            startActivity(backIntent)
                        }
                        // Security best practice: automatically disable the accessibility service once migration finishes
                        disableSelf()
                    }
                }
            } finally {
                recycleNodeCompat(root)
            }
        }
    }

    private fun nodeLabel(n: AccessibilityNodeInfo): String {
        val t = n.text?.toString()?.trim().orEmpty()
        if (t.isNotEmpty()) return t
        return n.contentDescription?.toString()?.trim().orEmpty()
    }

    private fun isDayHeaderLabel(s: String): Boolean {
        if (months.any { s.contains(it) }) return true
        if (weekdays.any { s.contains(it) }) return true
        return Regex("\\d{1,4}\\s*/\\s*\\d{1,2}").containsMatchIn(s)
    }

    private fun findDayHeaderNode(root: AccessibilityNodeInfo, sh: Int): AccessibilityNodeInfo? {
        return findNodeByPredicate(root) { label, r ->
            r.centerY() in 60..(sh * 0.42).toInt() && isDayHeaderLabel(label)
        }
    }

    private fun findPrevDayButton(root: AccessibilityNodeInfo, dateRect: Rect): AccessibilityNodeInfo? {
        return findNodeByPredicate(root) { _, r ->
            kotlin.math.abs(r.centerY() - dateRect.centerY()) < 80 && r.centerX() > dateRect.right
        }
    }

    private fun findNodeByPredicate(
        root: AccessibilityNodeInfo,
        pred: (String, Rect) -> Boolean
    ): AccessibilityNodeInfo? {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(AccessibilityNodeInfo.obtain(root))
        while (queue.isNotEmpty()) {
            val cur = queue.removeFirst()
            val rect = Rect()
            cur.getBoundsInScreen(rect)
            val label = nodeLabel(cur)
            if (cur.isVisibleToUser && rect.width() > 0 && rect.height() > 0 && pred(label, rect)) {
                while (queue.isNotEmpty()) recycleNodeCompat(queue.removeFirst())
                return cur
            }
            for (i in 0 until cur.childCount) {
                cur.getChild(i)?.let { queue.add(it) }
            }
            recycleNodeCompat(cur)
        }
        return null
    }

    private fun tryExpandOneHistoryOnScreen(root: AccessibilityNodeInfo): Boolean {
        val target = findNodeByPredicate(root) { label, r ->
            val isHistoryToggle = label.contains("الحركات") || label.contains("التفاصيل") || label.contains("سجل")
            val key = "${label}_${r.top / 40}"
            isHistoryToggle && !expandedCustomers.contains(key)
        } ?: return false

        val r = Rect()
        target.getBoundsInScreen(r)
        expandedCustomers.add("${nodeLabel(target)}_${r.top / 40}")
        val clicked = clickNodeOrBounds(target)
        recycleNodeCompat(target)
        return clicked
    }

    private fun clickNodeOrBounds(node: AccessibilityNodeInfo): Boolean {
        var cur: AccessibilityNodeInfo? = AccessibilityNodeInfo.obtain(node)
        var depth = 0
        while (cur != null && depth < 6) {
            if (cur.isClickable) {
                val ok = cur.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                recycleNodeCompat(cur)
                if (ok) return true
                break
            }
            val parent = cur.parent
            recycleNodeCompat(cur)
            cur = parent
            depth++
        }
        recycleNodeCompat(cur)
        val r = Rect()
        node.getBoundsInScreen(r)
        return tapScreen(r.exactCenterX(), r.exactCenterY())
    }

    private fun findScrollable(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(AccessibilityNodeInfo.obtain(root))
        while (queue.isNotEmpty()) {
            val cur = queue.removeFirst()
            if (cur.isScrollable) {
                while (queue.isNotEmpty()) recycleNodeCompat(queue.removeFirst())
                return cur
            }
            for (i in 0 until cur.childCount) {
                cur.getChild(i)?.let { queue.add(it) }
            }
            recycleNodeCompat(cur)
        }
        return null
    }

    private fun scrollScreen(root: AccessibilityNodeInfo, forward: Boolean, sw: Int, sh: Int) {
        val scrollable = findScrollable(root)
        if (scrollable != null) {
            val action = if (forward) {
                AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
            } else {
                AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
            }
            val ok = scrollable.performAction(action)
            recycleNodeCompat(scrollable)
            if (ok) return
        }
        val startY = if (forward) sh * 0.72f else sh * 0.32f
        val endY = if (forward) sh * 0.28f else sh * 0.76f
        val path = Path().apply {
            moveTo(sw * 0.5f, startY)
            lineTo(sw * 0.5f, endY)
        }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, 300L))
            .build()
        dispatchGesture(gesture, null, null)
    }

    private fun tapScreen(x: Float, y: Float): Boolean {
        if (x <= 0f || y <= 0f) return false
        val path = Path().apply { moveTo(x, y) }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, 60L))
            .build()
        return dispatchGesture(gesture, null, null)
    }

    private fun captureSnapshot(root: AccessibilityNodeInfo): String {
        val nodesArr = JSONArray()
        val sigBuilder = StringBuilder()

        fun walk(n: AccessibilityNodeInfo?, depth: Int) {
            if (n == null || depth > 55) return
            if (n.isVisibleToUser) {
                val rect = Rect()
                n.getBoundsInScreen(rect)
                val label = nodeLabel(n)
                if (label.isNotEmpty() && rect.width() > 0 && rect.height() > 0) {
                    val obj = JSONObject()
                        .put("t", label)
                        .put("x", rect.centerX())
                        .put("y", rect.centerY())
                        .put("top", rect.top)
                        .put("bot", rect.bottom)
                    nodesArr.put(obj)
                    sigBuilder.append(label).append('@').append(rect.top / 12).append('|')
                }
            }
            for (i in 0 until n.childCount) {
                val child = n.getChild(i)
                if (child != null) {
                    walk(child, depth + 1)
                    recycleNodeCompat(child)
                }
            }
        }

        walk(root, 0)
        val sig = sigBuilder.toString()
        val h = sig.hashCode()
        if (nodesArr.length() > 0 && h != lastSavedSnapshotHash && capturedFrames.size < MAX_FRAMES) {
            lastSavedSnapshotHash = h
            val frame = JSONObject()
                .put("ts", System.currentTimeMillis())
                .put("nodes", nodesArr)
            capturedFrames.add(frame)
            unsavedCount++
            // Debounced persistence: flush every 5 frames during scrolling to avoid UI jank
            if (unsavedCount >= 5) {
                persistFrames()
            }
        }
        return sig
    }

    private fun persistFrames() {
        if (capturedFrames.isEmpty() && unsavedCount == 0) return
        val arr = JSONArray()
        for (f in capturedFrames) {
            arr.put(f)
        }
        getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_FRAMES, arr.toString())
            .apply()
        unsavedCount = 0
    }
}
