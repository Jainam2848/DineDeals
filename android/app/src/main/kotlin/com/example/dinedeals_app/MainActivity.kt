package com.example.dinedeals_app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    private val CHANNEL = "com.example.dinedeals_app/deep_link"
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Set up method channel for deep link handling (optional, for future extensibility)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                // Handle initial link if app was opened from terminated state
                handleInitialLink(result)
            } else {
                result.notImplemented()
            }
        }
    }
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Handle deep link if app was opened from terminated state
        // Supabase SDK will automatically handle OAuth callbacks via intent filters
        handleDeepLink(intent)
    }
    
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        
        // Handle deep link if app was already running
        // Supabase SDK will automatically handle OAuth callbacks via intent filters
        handleDeepLink(intent)
    }
    
    private fun handleDeepLink(intent: Intent?) {
        val data: Uri? = intent?.data
        if (data != null) {
            // Log OAuth-related deep links for debugging
            val uriString = data.toString()
            if (uriString.contains("auth") || uriString.contains("callback") || uriString.contains("oauth")) {
                android.util.Log.d("MainActivity", "🔗 OAuth deep link received: $uriString")
                
                // Check for OAuth errors and log them
                val error = data.getQueryParameter("error")
                if (error != null) {
                    android.util.Log.e("MainActivity", "❌ OAuth error detected: $error")
                    android.util.Log.e("MainActivity", "   Error description: ${data.getQueryParameter("error_description")}")
                    android.util.Log.e("MainActivity", "   Error code: ${data.getQueryParameter("error_code")}")
                } else {
                    android.util.Log.d("MainActivity", "✅ OAuth callback received (no errors detected)")
                }
            }
            
            // Note: Supabase Flutter SDK automatically handles deep links for /auth/v1/callback
            // The intent filters in AndroidManifest ensure the app receives these links
            // No need to manually forward to Flutter - Supabase SDK handles it
        }
    }
    
    private fun handleInitialLink(result: MethodChannel.Result) {
        val intent = intent
        val data: Uri? = intent?.data
        if (data != null) {
            result.success(data.toString())
        } else {
            result.success(null)
        }
    }
}

