// Messenger: C-Typen für ios_decrypt_event aus flutter_vodozemac
// (rust/src/ios_ffi_bindings.rs). Die Funktionen selbst holt
// MegolmDecryptor.swift zur Laufzeit per dlsym aus der Bibliothek der App.
#ifndef NotificationService_Bridging_Header_h
#define NotificationService_Bridging_Header_h

typedef struct {
    char *plaintext;
    char *error;
} IOSDecryptResult;

#endif
