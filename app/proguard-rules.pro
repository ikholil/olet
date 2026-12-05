# Credential Manager / Google ID
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }

# Enum names are persisted in Room/DataStore as text; keep them stable.
-keep enum com.hikmahlab.olet.data.** { *; }

# Preserve source file and line numbers for Play Console / Android Vitals crash deobfuscation.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
