// Types of flutter_vodozemac's ios/README_NOTIFICATION_DECRYPT.md, as function
// pointers because the library is loaded via dlopen from the app bundle.
// Messenger: MegolmDecryptor.swift holt ios_decrypt_event zur Laufzeit per
// dlsym aus der Bibliothek der App (rust/src/ios_ffi_bindings.rs).
#ifndef NotificationService_Bridging_Header_h
#define NotificationService_Bridging_Header_h

#include <stdint.h>

typedef struct {
    char* plaintext;
    char* error;
} IOSDecryptResult;

typedef IOSDecryptResult (*IOSDecryptEventFn)(const char* pickled_session, const uint8_t* pickle_key, const char* ciphertext);
typedef void (*IOSFreeResultFn)(IOSDecryptResult result);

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
