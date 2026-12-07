package app.mydiandian

import androidx.credentials.exceptions.ClearCredentialProviderConfigurationException
import androidx.credentials.exceptions.ClearCredentialUnsupportedException
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialProviderConfigurationException
import androidx.credentials.exceptions.CreateCredentialUnknownException
import androidx.credentials.exceptions.CreateCredentialUnsupportedException
import androidx.credentials.exceptions.GetCredentialInterruptedException
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException
import androidx.credentials.exceptions.GetCredentialUnknownException
import androidx.credentials.exceptions.GetCredentialUnsupportedException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.restorecredential.E2eeUnavailableException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * What a failure of Credential Manager is for the app (chantier 9, lot 6):
 * the one piece of the native channel that decides something, tried here
 * without a phone.
 */
class RestoreKeyCodeTest {
    @Test
    fun aPhoneWithoutAKeyIsNoFailure() {
        assertEquals("none", restoreKeyCode(NoCredentialException()))
    }

    @Test
    fun noBackupOrNoScreenLockAsksForASecondTry() {
        assertEquals("e2ee", restoreKeyCode(E2eeUnavailableException("no end-to-end encryption")))
    }

    @Test
    fun aPhoneThatCannotHoldAKeySaysSo() {
        for (e in listOf<Throwable>(
            CreateCredentialProviderConfigurationException(),
            GetCredentialProviderConfigurationException(),
            ClearCredentialProviderConfigurationException(),
            CreateCredentialUnsupportedException(),
            GetCredentialUnsupportedException(),
            ClearCredentialUnsupportedException(),
        )) {
            assertEquals(e.javaClass.simpleName, "unsupported", restoreKeyCode(e))
        }
    }

    @Test
    fun anythingElseIsAFailureOfTheMoment() {
        for (e in listOf<Throwable>(
            GetCredentialInterruptedException(),
            GetCredentialUnknownException(),
            CreateCredentialCancellationException(),
            CreateCredentialUnknownException(),
            IllegalArgumentException("requestJson must not be empty"),
            RuntimeException(),
        )) {
            assertEquals(e.javaClass.simpleName, "failed", restoreKeyCode(e))
        }
    }

    // Final review of lot 6, M12: a release build renames classes (R8), so a class's own name
    // would reach the app's log as a letter. What is said is the type Credential Manager gives the
    // failure — a constant string — or a word of ours; and never longer than the app accepts.
    @Test
    fun aFailureIsNamedByItsTypeNotByItsClass() {
        val accepted = Regex("^[A-Za-z0-9_$.]{1,80}$")
        for (e in listOf(
            NoCredentialException(),
            GetCredentialInterruptedException(),
            GetCredentialProviderConfigurationException(),
            CreateCredentialCancellationException(),
            CreateCredentialUnknownException(),
            E2eeUnavailableException("no end-to-end encryption"),
            ClearCredentialUnsupportedException(),
        )) {
            val name = restoreKeyName(e)
            assertTrue("${e.javaClass.simpleName}: $name", accepted.matches(name))
            assertTrue("${e.javaClass.simpleName}: $name", name.contains("TYPE_"))
        }
        assertEquals("android.credentials.GetCredentialException.TYPE_NO_CREDENTIAL", restoreKeyName(NoCredentialException()))
        assertEquals("IllegalArgumentException", restoreKeyName(IllegalArgumentException("requestJson must not be empty")))
        assertEquals("Failure", restoreKeyName(RuntimeException("anything a phone may say")))
    }
}
