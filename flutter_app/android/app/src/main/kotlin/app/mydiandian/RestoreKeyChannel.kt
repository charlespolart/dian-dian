package app.mydiandian

import android.annotation.TargetApi
import android.content.Context
import android.os.Build
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CreateCredentialResponse
import androidx.credentials.CreateRestoreCredentialRequest
import androidx.credentials.CreateRestoreCredentialResponse
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetRestoreCredentialOption
import androidx.credentials.RestoreCredential
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.ClearCredentialProviderConfigurationException
import androidx.credentials.exceptions.ClearCredentialUnsupportedException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.CreateCredentialProviderConfigurationException
import androidx.credentials.exceptions.CreateCredentialUnsupportedException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException
import androidx.credentials.exceptions.GetCredentialUnsupportedException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.restorecredential.E2eeUnavailableException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * What a failure of Credential Manager is for the app (RestoreKeyCodeTest):
 * `none`, the phone holds no restore key; `e2ee`, the key cannot go to the
 * backup (no backup, or no screen lock) and is made again for a direct
 * transfer only; `unsupported`, this phone cannot hold one (Google Play
 * services absent or too old); `failed`, anything else — a failure of the
 * moment.
 */
internal fun restoreKeyCode(e: Throwable): String = when (e) {
    is NoCredentialException -> "none"
    is E2eeUnavailableException -> "e2ee"
    is CreateCredentialProviderConfigurationException,
    is GetCredentialProviderConfigurationException,
    is ClearCredentialProviderConfigurationException,
    is CreateCredentialUnsupportedException,
    is GetCredentialUnsupportedException,
    is ClearCredentialUnsupportedException -> "unsupported"
    else -> "failed"
}

/**
 * A failure's name, for the app's log: the type Credential Manager gives it
 * (a constant string), or a word of ours. Never the name of its class,
 * which a release build rewrites (R8), and never its message, which may
 * quote the request.
 */
internal fun restoreKeyName(e: Throwable): String = when (e) {
    is CreateCredentialException -> e.type
    is GetCredentialException -> e.type
    is ClearCredentialException -> e.type
    is IllegalArgumentException -> "IllegalArgumentException"
    else -> "Failure"
}

/**
 * The Android restore key (chantier 9, lot 6, case 89), for
 * `lib/services/restore_key.dart`: Google Play services make a key pair
 * bound to this app, and carry it to the person's next Android. Three calls
 * of Credential Manager, as Google's guide writes them — with callbacks
 * instead of coroutines, and the application's context: none of them shows
 * anything, none needs an Activity.
 *
 * `create(requestJson)` → `{response, cloud}`; `get(requestJson)` → the
 * signed answer, or null when the phone holds no key; `clear()`.
 * A failure says its kind and its name ([restoreKeyName]) — never its
 * message, which may quote the request.
 */
class RestoreKeyChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private val manager: CredentialManager by lazy { CredentialManager.create(context) }

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "app.mydiandian/restore_key").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // Restore keys exist from Android 9 (and Context.getMainExecutor with it).
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            result.error("unsupported", "AndroidBefore9", null)
            return
        }
        try {
            when (call.method) {
                "create" -> create(call.argument<String>("requestJson") ?: "", true, result)
                "get" -> get(call.argument<String>("requestJson") ?: "", result)
                "clear" -> clear(result)
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            // What the requests themselves refuse (an empty or malformed JSON), before any call.
            fail(result, e)
        }
    }

    @TargetApi(Build.VERSION_CODES.P)
    private fun create(requestJson: String, cloud: Boolean, result: MethodChannel.Result) {
        manager.createCredentialAsync(
            context,
            CreateRestoreCredentialRequest(requestJson, cloud),
            null,
            context.mainExecutor,
            object : CredentialManagerCallback<CreateCredentialResponse, CreateCredentialException> {
                override fun onResult(response: CreateCredentialResponse) {
                    if (response is CreateRestoreCredentialResponse) {
                        result.success(mapOf("response" to response.responseJson, "cloud" to cloud))
                    } else {
                        result.error("failed", "UnexpectedResponse", null)
                    }
                }

                override fun onError(e: CreateCredentialException) {
                    // No backup, or no screen lock: the key is made all the same,
                    // for a direct transfer from phone to phone only.
                    if (cloud && restoreKeyCode(e) == "e2ee") {
                        try {
                            create(requestJson, false, result)
                        } catch (again: Throwable) {
                            fail(result, again)
                        }
                    } else {
                        fail(result, e)
                    }
                }
            },
        )
    }

    @TargetApi(Build.VERSION_CODES.P)
    private fun get(requestJson: String, result: MethodChannel.Result) {
        manager.getCredentialAsync(
            context,
            // Never with another option: Credential Manager refuses the mix.
            GetCredentialRequest(listOf(GetRestoreCredentialOption(requestJson))),
            null,
            context.mainExecutor,
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) {
                    val credential = response.credential
                    if (credential is RestoreCredential) {
                        result.success(credential.authenticationResponseJson)
                    } else {
                        result.error("failed", "UnexpectedCredential", null)
                    }
                }

                override fun onError(e: GetCredentialException) {
                    if (restoreKeyCode(e) == "none") result.success(null) else fail(result, e)
                }
            },
        )
    }

    @TargetApi(Build.VERSION_CODES.P)
    private fun clear(result: MethodChannel.Result) {
        manager.clearCredentialStateAsync(
            // The typed request: one without a type leaves the restore key where it is.
            ClearCredentialStateRequest(ClearCredentialStateRequest.TYPE_CLEAR_RESTORE_CREDENTIAL),
            null,
            context.mainExecutor,
            object : CredentialManagerCallback<Void?, ClearCredentialException> {
                override fun onResult(response: Void?) {
                    result.success(null)
                }

                override fun onError(e: ClearCredentialException) {
                    fail(result, e)
                }
            },
        )
    }

    private fun fail(result: MethodChannel.Result, e: Throwable) {
        result.error(if (restoreKeyCode(e) == "unsupported") "unsupported" else "failed", restoreKeyName(e), null)
    }
}
