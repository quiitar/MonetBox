# Android 8 JIT can miscompile a large method of merged sing-ffi 1.15 core
# callbacks; findConnectionOwner then loses the app and matches Unknown traffic.
# Both these rules and disableHorizontalClassMerging in gradle.properties are
# required by the upstream fix (LxBox 0a9ee91da0, 15de87c9e4).
-keep class io.nekohasekai.libbox.** { *; }
-keep class com.leadaxe.lxbox.vpn.PlatformInterfaceWrapper { *; }
