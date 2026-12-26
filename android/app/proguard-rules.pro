# The Google account window looks its Play services half up by name, so the
# release build must not strip or rename it (developer.android.com, Credential
# Manager setup).
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
