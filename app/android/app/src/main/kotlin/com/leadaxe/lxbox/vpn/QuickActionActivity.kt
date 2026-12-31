package com.leadaxe.lxbox.vpn

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import com.leadaxe.lxbox.R

/** Private entry point for launcher and Quick Settings actions. */
class QuickActionActivity : Activity() {
    companion object {
        const val ACTION_CONNECT = "connect"
        const val ACTION_DISCONNECT = "disconnect"
        const val ACTION_TOGGLE = "toggle"
        private const val EXTRA_ACTION = "action"
        private const val STATE_TOKEN = "consent_token"
        private const val REQUEST_CONSENT = 7032

        fun intent(context: Context, action: String) =
            Intent(context, QuickActionActivity::class.java).apply {
                this.action = Intent.ACTION_MAIN
                putExtra(EXTRA_ACTION, action)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
    }

    private var consentToken: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        consentToken = savedInstanceState?.getString(STATE_TOKEN)
        if (consentToken != null) return
        val action = intent?.getStringExtra(EXTRA_ACTION)
        intent?.removeExtra(EXTRA_ACTION)
        try {
            when (action) {
                ACTION_CONNECT -> connect()
                ACTION_DISCONNECT -> { BoxVpnService.stop(applicationContext); finishAction() }
                ACTION_TOGGLE -> when (QuickSurfaceState.status()) {
                    VpnStatus.Stopped -> connect()
                    VpnStatus.Started -> { BoxVpnService.stop(applicationContext); finishAction() }
                    else -> finishAction()
                }
                else -> finishAction()
            }
        } catch (e: Exception) {
            consentToken?.let { BoxVpnService.cancelStartIntent(it) }
            Log.w("QuickActionActivity", "quick action failed", e)
            finishAction()
        }
    }

    private fun connect() {
        // A stale launcher frame must not open another consent dialog during a queued start.
        if (QuickSurfaceState.status() != VpnStatus.Stopped) {
            finishAction()
            return
        }
        val token = BoxVpnService.beginStartIntent()
        consentToken = token
        if (QuickSurfaceState.status() != VpnStatus.Stopped) {
            BoxVpnService.cancelStartIntent(token)
            finishAction()
            return
        }
        val prep = if (BootReceiver.hasTun(applicationContext)) VpnService.prepare(this) else null
        if (prep == null) {
            BoxVpnService.start(applicationContext, token = token)
            finishAction()
        } else {
            Toast.makeText(this, L10n.str(this, R.string.qc_first_open), Toast.LENGTH_SHORT).show()
            startActivityForResult(prep, REQUEST_CONSENT)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        consentToken?.let { outState.putString(STATE_TOKEN, it) }
        super.onSaveInstanceState(outState)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_CONSENT) return
        val token = consentToken
        if (token != null) {
            if (resultCode == RESULT_OK) {
                BoxVpnService.start(applicationContext, token = token)
            } else {
                BoxVpnService.cancelStartIntent(token)
                Toast.makeText(this, L10n.str(this, R.string.qc_consent_denied), Toast.LENGTH_SHORT).show()
            }
        }
        finishAction()
    }

    private fun finishAction() {
        consentToken = null
        LxBoxTileService.refreshTile(applicationContext)
        runCatching { com.leadaxe.lxbox.widget.MonetWidgets.refresh(applicationContext) }
        finish()
    }
}
