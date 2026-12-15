//! Olm und Megolm für die Mitteilungs-Extension (iOS).
//!
//! Den Raumschlüssel eines neuen Chats bekommt nur die laufende App: Die
//! Bridge schickt ihn als Olm-verschlüsselte To-Device-Nachricht. Die
//! Extension holt solche Nachrichten selbst vom Server (ohne sie zu
//! quittieren) und entschlüsselt sie hier mit dem Olm-Konto des Geräts aus der
//! Datenbank der App. Nichts wird zurückgeschrieben: Konto und Sitzungen
//! ändern sich nur im Speicher, die App verarbeitet dieselben Nachrichten
//! später wie gewohnt.
//!
//! Pickle-Format wie das matrix-SDK (flutter_vodozemac 0.9.0, vodozemac
//! 0.10.0): verschlüsselt mit `userId.toPickleKey()`, ältere mit dem
//! libolm-Format und der User-ID als Schlüssel.

use std::ffi::{CStr, CString};
use std::os::raw::c_char;

use vodozemac::megolm::{ExportedSessionKey, InboundGroupSession, MegolmMessage, SessionKey};
use vodozemac::olm::{Account, AccountPickle, OlmMessage, Session, SessionPickle};
use vodozemac::Curve25519PublicKey;

/// Ergebnis für Swift: genau eines der beiden Felder ist gesetzt.
#[repr(C)]
pub struct NcResult {
    pub plaintext: *mut c_char,
    pub error: *mut c_char,
}

impl NcResult {
    fn ok(text: String) -> Self {
        NcResult { plaintext: to_c(text), error: std::ptr::null_mut() }
    }

    fn err(text: impl Into<String>) -> Self {
        NcResult { plaintext: std::ptr::null_mut(), error: to_c(text.into()) }
    }
}

fn to_c(text: String) -> *mut c_char {
    CString::new(text.replace('\0', "")).map(CString::into_raw).unwrap_or(std::ptr::null_mut())
}

fn read<'a>(ptr: *const c_char, name: &str) -> Result<&'a str, String> {
    if ptr.is_null() {
        return Err(format!("{name} fehlt"));
    }
    unsafe { CStr::from_ptr(ptr) }.to_str().map_err(|_| format!("{name} ist kein UTF-8"))
}

/// `userId.toPickleKey()` des SDK: UTF-16-Codeeinheiten (unteres Byte), mit
/// Nullen auf 32 Bytes aufgefüllt bzw. abgeschnitten.
pub fn pickle_key(user_id: &str) -> [u8; 32] {
    let mut key = [0u8; 32];
    for (i, unit) in user_id.encode_utf16().take(32).enumerate() {
        key[i] = unit as u8;
    }
    key
}

fn unpickle_account(pickle: &str, user_id: &str) -> Result<Account, String> {
    if let Ok(p) = AccountPickle::from_encrypted(pickle, &pickle_key(user_id)) {
        return Ok(Account::from_pickle(p));
    }
    Account::from_libolm_pickle(pickle, user_id.as_bytes()).map_err(|_| "Konto nicht lesbar".into())
}

fn unpickle_session(pickle: &str, user_id: &str) -> Option<Session> {
    if let Ok(p) = SessionPickle::from_encrypted(pickle, &pickle_key(user_id)) {
        return Some(Session::from_pickle(p));
    }
    Session::from_libolm_pickle(pickle, user_id.as_bytes()).ok()
}

/// Entschlüsselt eine Olm-Nachricht (`m.olm.v1.curve25519-aes-sha2`):
/// erst mit den gespeicherten Sitzungen zu `sender_key`, bei einer
/// Pre-Key-Nachricht sonst mit einer neuen Sitzung aus dem Konto.
pub fn olm_decrypt(
    account_pickle: &str,
    session_pickles: &[String],
    user_id: &str,
    sender_key: &str,
    message_type: usize,
    body: &str,
) -> Result<String, String> {
    let bytes = base64_decode(body)?;
    let message =
        OlmMessage::from_parts(message_type, &bytes).map_err(|_| "Olm-Nachricht ungültig")?;

    for pickle in session_pickles {
        if let Some(mut session) = unpickle_session(pickle, user_id) {
            if let Ok(plaintext) = session.decrypt(&message) {
                return String::from_utf8(plaintext).map_err(|_| "kein UTF-8".into());
            }
        }
    }

    let OlmMessage::PreKey(pre_key) = &message else {
        return Err("keine passende Olm-Sitzung".into());
    };
    let their_key = Curve25519PublicKey::from_base64(sender_key).map_err(|_| "Absenderschlüssel ungültig")?;
    let mut account = unpickle_account(account_pickle, user_id)?;
    let result = account
        .create_inbound_session(vodozemac::olm::SessionConfig::version_1(), their_key, pre_key)
        .map_err(|_| "neue Olm-Sitzung abgelehnt")?;
    String::from_utf8(result.plaintext).map_err(|_| "kein UTF-8".into())
}

/// Entschlüsselt eine Megolm-Nachricht mit dem Sitzungsschlüssel aus einem
/// `m.room_key` (`session_key`, Base64).
pub fn megolm_decrypt(session_key: &str, ciphertext: &str) -> Result<String, String> {
    // m.room_key bringt einen Sitzungsschlüssel, m.forwarded_room_key einen
    // exportierten.
    let config = vodozemac::megolm::SessionConfig::version_1();
    let mut session = match SessionKey::from_base64(session_key) {
        Ok(key) => InboundGroupSession::new(&key, config),
        Err(_) => {
            let key = ExportedSessionKey::from_base64(session_key).map_err(|_| "Sitzungsschlüssel ungültig")?;
            InboundGroupSession::import(&key, config)
        }
    };
    let message = MegolmMessage::from_base64(ciphertext).map_err(|_| "Megolm-Nachricht ungültig")?;
    let decrypted = session.decrypt(&message).map_err(|_| "Megolm abgelehnt")?;
    String::from_utf8(decrypted.plaintext).map_err(|_| "kein UTF-8".into())
}

fn base64_decode(input: &str) -> Result<Vec<u8>, String> {
    // Matrix nutzt Base64 ohne Auffüllung; beides annehmen.
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = Vec::with_capacity(input.len() * 3 / 4);
    let mut buffer = 0u32;
    let mut bits = 0u32;
    for c in input.bytes() {
        if c == b'=' {
            break;
        }
        let value = TABLE.iter().position(|&t| t == c).ok_or("Base64 ungültig")? as u32;
        buffer = (buffer << 6) | value;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((buffer >> bits) as u8);
            buffer &= (1 << bits) - 1;
        }
    }
    Ok(out)
}

// ---------------------------------------------------------------------------
// C-Schnittstelle für Swift

/// `session_pickles_json`: JSON-Liste der Pickles aus `box_olm_session`
/// für diesen Absenderschlüssel (darf leer sein).
#[no_mangle]
pub extern "C" fn nc_olm_decrypt(
    account_pickle: *const c_char,
    session_pickles_json: *const c_char,
    user_id: *const c_char,
    sender_key: *const c_char,
    message_type: u32,
    body: *const c_char,
) -> NcResult {
    let run = || -> Result<String, String> {
        let pickles: Vec<String> = serde_json::from_str(read(session_pickles_json, "Sitzungen")?)
            .map_err(|_| "Sitzungsliste ungültig")?;
        olm_decrypt(
            read(account_pickle, "Konto")?,
            &pickles,
            read(user_id, "User-ID")?,
            read(sender_key, "Absenderschlüssel")?,
            message_type as usize,
            read(body, "Nachricht")?,
        )
    };
    match run() {
        Ok(text) => NcResult::ok(text),
        Err(e) => NcResult::err(e),
    }
}

#[no_mangle]
pub extern "C" fn nc_megolm_decrypt(session_key: *const c_char, ciphertext: *const c_char) -> NcResult {
    let run = || megolm_decrypt(read(session_key, "Sitzungsschlüssel")?, read(ciphertext, "Nachricht")?);
    match run() {
        Ok(text) => NcResult::ok(text),
        Err(e) => NcResult::err(e),
    }
}

#[no_mangle]
pub extern "C" fn nc_free_result(result: NcResult) {
    unsafe {
        if !result.plaintext.is_null() {
            drop(CString::from_raw(result.plaintext));
        }
        if !result.error.is_null() {
            drop(CString::from_raw(result.error));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use vodozemac::megolm::GroupSession;

    const ALICE: &str = "@alice:example.org";
    const BOB: &str = "@bob:example.org";

    fn b64(bytes: &[u8]) -> String {
        const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        let mut out = String::new();
        for chunk in bytes.chunks(3) {
            let n = chunk.iter().fold(0u32, |acc, &b| (acc << 8) | b as u32) << (8 * (3 - chunk.len()));
            for i in 0..=chunk.len() {
                out.push(TABLE[((n >> (18 - 6 * i)) & 63) as usize] as char);
            }
        }
        out
    }

    #[test]
    fn raumschluessel_ueber_neue_olm_sitzung_und_dann_megolm() {
        // Bob ist das iPhone (Konto gepickelt wie das SDK), Alice die Bridge.
        let mut bob = Account::new();
        bob.generate_one_time_keys(1);
        let otk = *bob.one_time_keys().values().next().unwrap();
        bob.mark_keys_as_published();
        let bob_pickle = bob.pickle().encrypt(&pickle_key(BOB));

        let alice = Account::new();
        let mut outbound = alice.create_outbound_session(
            vodozemac::olm::SessionConfig::version_1(),
            bob.curve25519_key(),
            otk,
        )
        .unwrap();

        let mut group = GroupSession::new(vodozemac::megolm::SessionConfig::version_1());
        let room_key = format!(
            r#"{{"type":"m.room_key","content":{{"room_id":"!r:x","session_id":"{}","session_key":"{}"}}}}"#,
            group.session_id(),
            group.session_key().to_base64()
        );
        let olm = outbound.encrypt(&room_key).unwrap();
        let (message_type, ciphertext) = olm.to_parts();

        let plaintext = olm_decrypt(
            &bob_pickle,
            &[],
            BOB,
            &alice.curve25519_key().to_base64(),
            message_type,
            &b64(&ciphertext),
        )
        .unwrap();
        assert_eq!(plaintext, room_key);

        let event = group.encrypt(r#"{"type":"m.room.message","content":{"body":"Hallo"}}"#);
        let json: serde_json::Value = serde_json::from_str(&plaintext).unwrap();
        let session_key = json["content"]["session_key"].as_str().unwrap();
        let text = megolm_decrypt(session_key, &event.to_base64()).unwrap();
        assert!(text.contains("Hallo"));

        // Weitergeleitet (exportiert ab Index 0) geht genauso.
        let mut inbound = InboundGroupSession::new(
            &SessionKey::from_base64(session_key).unwrap(),
            vodozemac::megolm::SessionConfig::version_1(),
        );
        let exported = inbound.export_at(0).unwrap().to_base64();
        assert!(megolm_decrypt(&exported, &event.to_base64()).unwrap().contains("Hallo"));
    }

    #[test]
    fn falsches_konto_wird_abgelehnt() {
        let mut bob = Account::new();
        bob.generate_one_time_keys(1);
        let otk = *bob.one_time_keys().values().next().unwrap();
        let other = Account::new().pickle().encrypt(&pickle_key(BOB));
        let alice = Account::new();
        let mut outbound = alice.create_outbound_session(
            vodozemac::olm::SessionConfig::version_1(),
            bob.curve25519_key(),
            otk,
        )
        .unwrap();
        let (t, c) = outbound.encrypt("x").unwrap().to_parts();
        assert!(olm_decrypt(&other, &[], BOB, &alice.curve25519_key().to_base64(), t, &b64(&c)).is_err());
        let _ = ALICE;
    }

    #[test]
    fn pickle_key_wie_das_sdk() {
        let key = pickle_key("@a:b");
        assert_eq!(&key[..4], b"@a:b");
        assert!(key[4..].iter().all(|&b| b == 0));
    }
}
