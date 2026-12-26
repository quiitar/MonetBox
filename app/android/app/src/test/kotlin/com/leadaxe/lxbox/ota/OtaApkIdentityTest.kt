package com.leadaxe.lxbox.ota

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class OtaApkIdentityTest {
    private val current = OtaApkIdentity("com.leadaxe.lxbox", "2.27.2", 22702502L, setOf("A"), 24)
    private val update = current.copy(versionName = "2.28.0", versionCode = 22800502L)

    @Test
    fun acceptsHigherVersionOfSamePackageAndSigner() {
        assertNull(otaIdentityProblem(current, update, "2.28.0", 35))
    }

    @Test
    fun rejectsWrongPackage() {
        assertEquals("PACKAGE", otaIdentityProblem(current, update.copy(packageName = "other.app"), "2.28.0", 35))
    }

    @Test
    fun rejectsArchiveOfWrongVersionEvenWhenCodeIsHigher() {
        assertEquals("VERSION", otaIdentityProblem(current, update.copy(versionName = "2.29.0"), "2.28.0", 35))
    }

    @Test
    fun rejectsEqualOrLowerAndroidVersionCode() {
        for (code in listOf(current.versionCode, current.versionCode - 1)) {
            assertEquals("VERSION", otaIdentityProblem(current, update.copy(versionCode = code), "2.28.0", 35))
        }
    }

    @Test
    fun rejectsMissingOrDifferentSignerAndUnmatchedSignerSet() {
        for (signers in listOf(emptySet(), setOf("B"), setOf("A", "B"))) {
            assertEquals("SIGNATURE", otaIdentityProblem(current, update.copy(signers = signers), "2.28.0", 35))
        }
    }

    @Test
    fun rejectsArchiveRequiringNewerAndroid() {
        assertEquals("INCOMPATIBLE", otaIdentityProblem(current, update.copy(minSdk = 36), "2.28.0", 35))
    }
}
