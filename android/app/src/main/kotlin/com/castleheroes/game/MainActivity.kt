package com.castleheroes.game

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        val report = if (savedInstanceState == null) CrashLog.pending(this) else null
        super.onCreate(savedInstanceState)
        if (report != null) {
            // Show the reason before the game starts again (it may crash again).
            startActivity(Intent(this, CrashReportActivity::class.java).putExtra("report", report))
            finish()
        }
    }
}

/** Plain Android screen (no Flutter) with the last crash and a share button. */
class CrashReportActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val report = intent.getStringExtra("report") ?: ""
        val pad = (16 * resources.displayMetrics.density).toInt()
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad * 2, pad, pad)
            setBackgroundColor(Color.WHITE)
        }
        layout.addView(TextView(this).apply {
            text = "توقّفت اللعبة في المرة السابقة.\nاضغط «إرسال التقرير» وأرسله للمطوّر."
            textSize = 18f
            setTextColor(Color.BLACK)
            gravity = Gravity.CENTER
        })
        layout.addView(Button(this).apply {
            text = "إرسال التقرير"
            setOnClickListener {
                val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                    .putExtra(Intent.EXTRA_TEXT, report)
                startActivity(Intent.createChooser(send, "إرسال التقرير"))
            }
        })
        layout.addView(Button(this).apply {
            text = "متابعة إلى اللعبة"
            setOnClickListener {
                CrashLog.clear(this@CrashReportActivity)
                startActivity(Intent(this@CrashReportActivity, MainActivity::class.java))
                finish()
            }
        })
        layout.addView(ScrollView(this).apply {
            addView(TextView(this@CrashReportActivity).apply {
                text = report
                textSize = 11f
                setTextColor(Color.DKGRAY)
                setTextIsSelectable(true)
            })
        }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))
        setContentView(layout)
    }
}
