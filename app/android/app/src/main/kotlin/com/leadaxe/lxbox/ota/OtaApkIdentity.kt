package com.leadaxe.lxbox.ota

// Match the CI release grammar. Android versionCode reserves 1..49 for RC;
// only canonical decimal RC suffixes are accepted (no zero or leading zero).
private val otaReleaseVersion = Regex(
    """[0-9]+\.[0-9]+\.[0-9]+(?:-hotfix[1-9][0-9]*|-rc\.(?:[1-9]|[1-4][0-9]))?""",
)
private val otaAbis = setOf("arm64-v8a", "armeabi-v7a", "x86_64", "universal")

internal fun otaReleaseVersionAllowed(version: String): Boolean =
    otaReleaseVersion.matches(version)

// Filename and archive version must agree on the exact selected release.
// Keep the inherited LxBox APK basename for CI/OTA compatibility.
internal fun otaApkNameMatchesRelease(name: String, expectedVersion: String): Boolean =
    otaReleaseVersionAllowed(expectedVersion) &&
        otaAbis.any { abi -> name == "LxBox-v$expectedVersion-$abi.apk" }

internal data class OtaApkIdentity(
    val packageName: String,
    val versionName: String?,
    val versionCode: Long,
    val signers: Set<String>,
    val minSdk: Int,
)

// Deliberately require the same current set of signers. An unplanned key
// change must not lead to an APK handoff, even if its package/name match.
internal fun otaIdentityProblem(
    installed: OtaApkIdentity,
    archive: OtaApkIdentity,
    releaseVersion: String,
    deviceSdk: Int,
): String? = when {
    archive.packageName != installed.packageName -> "PACKAGE"
    archive.versionName != releaseVersion || archive.versionCode <= installed.versionCode -> "VERSION"
    archive.signers.isEmpty() || archive.signers != installed.signers -> "SIGNATURE"
    archive.minSdk > deviceSdk -> "INCOMPATIBLE"
    else -> null
}
