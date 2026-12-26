package com.leadaxe.lxbox.ota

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
