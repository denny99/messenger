// Messenger: C-Typen für ios_decrypt_event aus flutter_vodozemac
// (rust/src/ios_ffi_bindings.rs). Die Funktionen selbst holt
// MegolmDecryptor.swift zur Laufzeit per dlsym aus der Bibliothek der App.
#ifndef NotificationService_Bridging_Header_h
#define NotificationService_Bridging_Header_h

typedef struct {
    char *plaintext;
    char *error;
} IOSDecryptResult;

// Messenger: ausstehende Raumschlüssel (ios/NotificationCrypto, statisch
// gelinkt): Olm-Nachrichten mit dem Konto des Geräts, Megolm mit dem
// Sitzungsschlüssel daraus.
typedef struct {
    char *plaintext;
    char *error;
} NcResult;

NcResult nc_olm_decrypt(const char *account_pickle,
                        const char *session_pickles_json,
                        const char *user_id,
                        const char *sender_key,
                        unsigned int message_type,
                        const char *body);
NcResult nc_megolm_decrypt(const char *session_key, const char *ciphertext);
void nc_free_result(NcResult result);

#endif
