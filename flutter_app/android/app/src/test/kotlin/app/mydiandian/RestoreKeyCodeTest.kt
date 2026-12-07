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
}
