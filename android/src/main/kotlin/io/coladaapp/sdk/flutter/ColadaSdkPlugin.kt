package io.coladaapp.sdk.flutter

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.coladaapp.sdk.AttributionListener
import io.coladaapp.sdk.AttributionResult
import io.coladaapp.sdk.Colada
import io.coladaapp.sdk.ColadaConfig
import io.coladaapp.sdk.ColadaLogLevel
import io.coladaapp.sdk.ColadaLogSink
import io.coladaapp.sdk.DeferredDeepLink
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry.NewIntentListener

class ColadaSdkPlugin :
    FlutterPlugin,
    ActivityAware,
    NewIntentListener,
    ColadaHostApi {
    private val mainHandler = Handler(Looper.getMainLooper())

    private var applicationContext: Context? = null
    private var activityBinding: ActivityPluginBinding? = null

    private var initialized = false

    private var autoForward = true

    private var attributionEventSink: PigeonEventSink<NativeAttribution>? = null
    private var logEventSink: PigeonEventSink<NativeLogRecord>? = null

    private var pendingAttributionListen = false

    private val pendingLinks = ArrayDeque<String>()
    private var coldStartHandled = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        val messenger = binding.binaryMessenger
        ColadaHostApi.setUp(messenger, this)
        AttributionResolvedStreamHandler.register(messenger, attributionStreamHandler)
        LogEmittedStreamHandler.register(messenger, logStreamHandler)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        ColadaHostApi.setUp(binding.binaryMessenger, null)
        Colada.removeAttributionListener(attributionListener)
        attributionEventSink = null
        logEventSink = null
        applicationContext = null
    }

    override fun initialize(config: NativeConfig, callback: (Result<Unit>) -> Unit) {
        val ctx = applicationContext
        if (ctx == null) {
            callback(
                Result.failure(
                    coladaError(
                        ColadaErrorCode.NOT_INITIALIZED,
                        "Plugin is not attached to an engine.",
                    ),
                ),
            )
            return
        }
        autoForward = config.automaticDeepLinkForwarding
        try {
            val nativeConfig = ColadaConfig(
                config.publicTenantKey,
                ColadaConfig.DEFAULT_BASE_URL,
                config.debug,
                config.strictMode,
                config.existingDeviceId,
                nativeLogSink,
            )
            Colada.initialize(activityBinding?.activity ?: ctx, nativeConfig)
            initialized = true

            if (pendingAttributionListen) {
                Colada.addAttributionListener(attributionListener)
                pendingAttributionListen = false
            }
            drainPendingLinks()

            callback(Result.success(Unit))
        } catch (e: Exception) {
            callback(
                Result.failure(
                    coladaError(
                        ColadaErrorCode.INVALID_CONFIG,
                        e.message ?: "The native SDK rejected the configuration.",
                    ),
                ),
            )
        }
    }

    override fun isInitialized(callback: (Result<Boolean>) -> Unit) {
        callback(Result.success(Colada.isInitialized))
    }

    override fun deviceId(callback: (Result<String?>) -> Unit) {
        callback(Result.success(Colada.deviceId))
    }

    override fun setUser(
        externalUserId: String,
        name: String?,
        email: String?,
        phoneNumber: String?,
        callback: (Result<Unit>) -> Unit,
    ) {
        Colada.setUser(externalUserId, name, email, phoneNumber)
        callback(Result.success(Unit))
    }

    override fun clearUser(callback: (Result<Unit>) -> Unit) {
        Colada.clearUser()
        callback(Result.success(Unit))
    }

    override fun track(
        eventName: String,
        metadata: Map<String, Any?>,
        eventId: String?,
        callback: (Result<Unit>) -> Unit,
    ) {
        try {
            Colada.track(eventName, metadata, eventId)
            callback(Result.success(Unit))
        } catch (e: IllegalArgumentException) {
            callback(
                Result.failure(
                    coladaError(
                        ColadaErrorCode.INVALID_EVENT,
                        e.message ?: "The native SDK rejected the event.",
                    ),
                ),
            )
        }
    }

    override fun flush(callback: (Result<Unit>) -> Unit) {
        Colada.flush()
        callback(Result.success(Unit))
    }

    override fun currentAttribution(callback: (Result<NativeAttribution?>) -> Unit) {
        callback(Result.success(Colada.attribution?.toNative()))
    }

    override fun consumeDeferredDeepLink(
        callback: (Result<NativeDeferredDeepLink?>) -> Unit,
    ) {
        callback(Result.success(Colada.consumeDeferredDeepLink()?.toNative()))
    }

    override fun handleDeepLink(url: String, callback: (Result<Unit>) -> Unit) {
        Colada.handleDeepLink(url)
        callback(Result.success(Unit))
    }

    private val attributionStreamHandler = object : AttributionResolvedStreamHandler() {
        override fun onListen(p0: Any?, sink: PigeonEventSink<NativeAttribution>) {
            attributionEventSink = sink
            if (initialized) {
                Colada.addAttributionListener(attributionListener)
            } else {
                pendingAttributionListen = true
            }
        }

        override fun onCancel(p0: Any?) {
            attributionEventSink = null
            pendingAttributionListen = false
            Colada.removeAttributionListener(attributionListener)
        }
    }

    private val logStreamHandler = object : LogEmittedStreamHandler() {
        override fun onListen(p0: Any?, sink: PigeonEventSink<NativeLogRecord>) {
            logEventSink = sink
        }

        override fun onCancel(p0: Any?) {
            logEventSink = null
        }
    }

    private val attributionListener = object : AttributionListener {
        override fun onAttributionResolved(result: AttributionResult) {
            val native = result.toNative()
            mainHandler.post { attributionEventSink?.success(native) }
        }
    }

    private val nativeLogSink = object : ColadaLogSink {
        override fun onLog(level: ColadaLogLevel, message: String, error: Throwable?) {
            val record = NativeLogRecord(
                level = level.name.lowercase(),
                message = message,
                error = error?.toString(),
            )
            mainHandler.post { logEventSink?.success(record) }
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addOnNewIntentListener(this)
        handleColdStartIntent(binding.activity)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addOnNewIntentListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }

    override fun onNewIntent(intent: Intent): Boolean {
        forwardIntent(intent)
        return false
    }

    private fun handleColdStartIntent(activity: Activity) {
        if (coldStartHandled) return
        coldStartHandled = true
        val intent = activity.intent ?: return
        if (isNewLaunchLink(activity, intent.dataString ?: return)) forwardIntent(intent)
    }

    /** False when this link already opened the app in the same task. */
    private fun isNewLaunchLink(activity: Activity, url: String): Boolean = try {
        val saved = activity.getSharedPreferences("colada_flutter", Context.MODE_PRIVATE)
        val launch = "${activity.taskId}:${url.hashCode()}"
        val isNew = launch != saved.getString("launch_link", null)
        if (isNew) saved.edit().putString("launch_link", launch).apply()
        isNew
    } catch (e: RuntimeException) {
        true
    }

    private fun forwardIntent(intent: Intent) {
        val url = intent.dataString ?: return
        if (initialized) {
            if (autoForward) Colada.handleDeepLink(url)
        } else {
            if (pendingLinks.size >= MAX_PENDING_LINKS) pendingLinks.removeFirst()
            pendingLinks.addLast(url)
        }
    }

    private fun drainPendingLinks() {
        val links = pendingLinks.toList()
        pendingLinks.clear()
        if (!autoForward) return
        for (url in links) Colada.handleDeepLink(url)
    }

    private fun AttributionResult.toNative(): NativeAttribution = NativeAttribution(
        matched = matched,
        matchMethod = matchMethod.wireValue,
        utmSource = utmSource,
        utmCampaign = utmCampaign,
        utmMedium = utmMedium,
        utmContent = utmContent,
        utmTerm = utmTerm,
        clickId = clickId,
        attributionId = attributionId,
        tenantKey = tenantKey,
        deferredDeepLink = deferredDeepLink?.toNative(),
        extras = extras,
    )

    private fun DeferredDeepLink.toNative(): NativeDeferredDeepLink =
        NativeDeferredDeepLink(extras = extras)

    private companion object {
        const val MAX_PENDING_LINKS = 5
    }
}

object ColadaErrorCode {
    const val NOT_INITIALIZED = "colada/not-initialized"
    const val INVALID_CONFIG = "colada/invalid-config"
    const val INVALID_EVENT = "colada/invalid-event"
    const val MISSING_USER = "colada/missing-user"
    const val BACKEND_REJECTED = "colada/backend-rejected"
    const val DELIVERY_FAILED = "colada/delivery-failed"
    const val NETWORK = "colada/network"
    const val TOKEN_EXPIRED = "colada/token-expired"
    const val DEVICE_IDENTITY_UNAVAILABLE = "colada/device-identity-unavailable"
    const val TRACKING_BLOCKED = "colada/tracking-blocked"
    const val UNSUPPORTED = "colada/unsupported"
}

internal fun coladaError(
    code: String,
    message: String,
    details: Map<String, Any?>? = null,
): FlutterError = FlutterError(code, message, details)
