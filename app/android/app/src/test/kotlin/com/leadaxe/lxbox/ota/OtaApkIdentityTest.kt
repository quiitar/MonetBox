package com.leadaxe.lxbox.ota

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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

    @Test
    fun acceptsEachCanonicalRcAndExistingStableHotfixFilename() {
        val releases = listOf("2.28.0", "2.28.0-hotfix1", "2.28.0-hotfix10") +
            (1..49).map { "2.28.0-rc.$it" }
        val abis = listOf("arm64-v8a", "armeabi-v7a", "x86_64", "universal")
        for (release in releases) {
            assertTrue(release, otaReleaseVersionAllowed(release))
            for (abi in abis) {
                val name = "LxBox-v$release-$abi.apk"
                assertTrue(name, otaApkNameMatchesRelease(name, release))
            }
        }
    }

    @Test
    fun rejectsNonCanonicalOrOutOfRangeRcSuffixes() {
        val invalid = listOf(
            "2.28.0-rc.0", "2.28.0-rc.00", "2.28.0-rc.01", "2.28.0-rc.049",
            "2.28.0-rc.50", "2.28.0-rc.99", "2.28.0-rc.999999999999999999",
            "2.28.0-rc.-1", "2.28.0-rc.+1", "2.28.0-rc.١", "2.28.0-rc.",
            "2.28.0-rc.1 ", "2.28.0-rc.1\n", "2.28.0-RC.1",
            "2.28.0-rc.1-hotfix1", "2.28.0-dev.1", "2.28.0-beta.1",
            "2.28.0-hotfix0", "2.28.0-hotfix01", "v2.28.0-rc.1",
        )
        for (release in invalid) {
            assertFalse(release, otaReleaseVersionAllowed(release))
            assertFalse(release, otaApkNameMatchesRelease("LxBox-v$release-universal.apk", release))
        }
    }

    @Test
    fun filenameMustBelongToExactRequestedReleaseAndAllowlistedAbi() {
        val expected = "2.28.0-rc.10"
        val invalid = listOf(
            "LxBox-v2.28.0-rc.1-arm64-v8a.apk",
            "LxBox-v2.28.0-rc.01-arm64-v8a.apk",
            "LxBox-v2.28.0-arm64-v8a.apk",
            "LxBox-v2.28.0-hotfix10-arm64-v8a.apk",
            "LxBox-v2.28.0-rc.10-x86.apk",
            "LxBox-v2.28.0-rc.10-ARM64-V8A.apk",
            "LxBox-v2.28.0-rc.10-arm64-v8a.apk.part",
            "LxBox-v2.28.0-rc.10-arm64-v8a.apk\n",
            "LxBox-v2.28.0-rc.10-arm64-v8a.APK",
            "MonetBox-v2.28.0-rc.10-arm64-v8a.apk",
            "../LxBox-v2.28.0-rc.10-arm64-v8a.apk",
        )
        for (name in invalid) {
            assertFalse(name, otaApkNameMatchesRelease(name, expected))
        }
        assertTrue(otaApkNameMatchesRelease("LxBox-v2.28.0-rc.10-arm64-v8a.apk", expected))
    }

    @Test
    fun rcMustStillPassSamePackageSignerSdkAndMonotoneAndroidVersionCode() {
        val rc = current.copy(versionName = "2.28.0-rc.1", versionCode = 22800012L)
        val expected = "2.28.0-rc.1"
        assertNull(otaIdentityProblem(current, rc, expected, 35))
        assertEquals("PACKAGE", otaIdentityProblem(current, rc.copy(packageName = "other.app"), expected, 35))
        assertEquals("SIGNATURE", otaIdentityProblem(current, rc.copy(signers = setOf("B")), expected, 35))
        assertEquals("VERSION", otaIdentityProblem(current, rc.copy(versionName = "2.28.0-rc.2"), expected, 35))
        assertEquals("VERSION", otaIdentityProblem(current, rc.copy(versionCode = current.versionCode), expected, 35))
        assertEquals("INCOMPATIBLE", otaIdentityProblem(current, rc.copy(minSdk = 36), expected, 35))

        // A final build of the same version cannot be replaced by an RC.
        val stable = rc.copy(versionName = "2.28.0", versionCode = 22800502L)
        assertEquals("VERSION", otaIdentityProblem(stable, rc, expected, 35))
        assertNull(otaIdentityProblem(rc, stable, "2.28.0", 35))
    }
}
