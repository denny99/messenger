package chat.fluffy.fluffychat

import android.Manifest
import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.database.Cursor
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Email
import android.provider.ContactsContract.CommonDataKinds.Event
import android.provider.ContactsContract.CommonDataKinds.Im
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.Photo
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import android.provider.ContactsContract.CommonDataKinds.Website
import android.provider.ContactsContract.Contacts
import android.provider.ContactsContract.Data
import android.provider.ContactsContract.RawContacts
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Das Adressbuch für lib/contacts/contact_book.dart, mit denselben Methoden
 * wie registerContactsChannel in ios/Runner/AppDelegate.swift.
 *
 * Schreiben nur hinzufügend: addToContact und createContact legen an, was noch
 * fehlt, und löschen oder überschreiben nie. Profile in Netzen kennt Android
 * nicht, sie liegen als Chat-Adresse (Im) mit dem Netz als eigenem Protokoll.
 */
class ContactsChannel(
    messenger: BinaryMessenger,
    private val context: Context,
    /** Zeigt die Systemabfrage und ruft mit der Antwort zurück. */
    private val requestPermission: ((Boolean) -> Unit) -> Unit,
) {
    private val channel = MethodChannel(messenger, NAME)
    private val resolver: ContentResolver = context.contentResolver
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val preferences =
        context.getSharedPreferences("contacts_channel", Context.MODE_PRIVATE)
    private var observing = false

    private val observer = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) {
            channel.invokeMethod("changed", null)
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(status())
                "requestAccess" -> requestPermission { granted ->
                    preferences.edit().putBoolean(ASKED, true).apply()
                    result.success(granted)
                }
                "getAll" -> inBackground(result) {
                    observeChanges()
                    fetchAll()
                }
                "addToContact" -> inBackground(result) {
                    addToContact(
                        call.argument<String>("id") ?: "",
                        call.argument<Map<String, Any?>>("payload") ?: emptyMap(),
                    )
                }
                "createContact" -> inBackground(result) {
                    createContact(call.arguments<Map<String, Any?>>() ?: emptyMap())
                }
                "containers" -> inBackground(result) { containers() }
                "defaultContainer" -> inBackground(result) {
                    val container = containers().firstOrNull { it["isDefault"] == true }
                    mapOf(
                        "name" to (container?.get("name") ?: ""),
                        "type" to (container?.get("type") ?: ""),
                    )
                }
                "openContact" -> result.success(openContact(call.arguments as? String ?: ""))
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        if (observing) resolver.unregisterContentObserver(observer)
        observing = false
        worker.shutdown()
    }

    /** Arbeitet im Hintergrund und antwortet auf dem Hauptthread. */
    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("contacts", e.message, null) }
            }
        }
    }

    /**
     * Android unterscheidet „nie gefragt“ nicht von „abgelehnt“. Gefragt wird
     * deshalb einmal, danach zeigt die Seite Kontakte den Hinweis auf die
     * Systemeinstellungen.
     */
    private fun status(): String {
        val granted = PERMISSIONS.all {
            context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
        }
        return when {
            granted -> "authorized"
            preferences.getBoolean(ASKED, false) -> "denied"
            else -> "notDetermined"
        }
    }

    private fun observeChanges() {
        if (observing) return
        resolver.registerContentObserver(Contacts.CONTENT_URI, true, observer)
        observing = true
    }

    // Lesen

    private data class Account(val name: String?, val type: String?) {
        val isLocal get() = type == null || LOCAL_HINTS.any { type.contains(it) }

        /** Der Typ, wie ihn contact_book.dart kennt. */
        val kind
            get() = when {
                type == "com.google" -> "google"
                type != null && (type.contains("exchange") || type.contains("eas")) -> "exchange"
                isLocal -> "local"
                else -> "cardDAV"
            }

        /** Das Gerät selbst hat keinen Namen, Dart schreibt „Auf diesem Gerät“. */
        val label get() = if (isLocal) "" else name ?: ""
        val id get() = if (type == null) LOCAL_ID else "$type|${name ?: ""}"
    }

    private class Entry(val name: String) {
        val phones = mutableListOf<Map<String, String>>()
        val emails = mutableListOf<String>()
        val profiles = mutableListOf<Map<String, String>>()
        val urls = mutableListOf<Map<String, String>>()
        var thumbnail: ByteArray? = null
        var birthday: Map<String, Int>? = null
    }

    /** Kontotypen, in die andere Apps schreiben dürfen; null: nicht sichtbar. */
    private val uploading: Map<String, Boolean> by lazy {
        ContentResolver.getSyncAdapterTypes()
            .filter { it.authority == ContactsContract.AUTHORITY }
            .associate { it.accountType to it.supportsUploading() }
    }

    /**
     * Messenger wie WhatsApp legen eigene, nur für sie gedachte Einträge an.
     * Dorthin wird nie geschrieben, auch nicht, wenn ihr Konto hier nicht
     * sichtbar ist.
     */
    private fun isWritable(account: Account): Boolean {
        val type = account.type ?: return true
        if (type.contains("sim")) return false
        return type == "com.google" || uploading[type] ?: account.isLocal
    }

    private fun fetchAll(): List<Map<String, Any?>> {
        val accounts = accountsByContact()
        val entries = LinkedHashMap<Long, Entry>()
        val keys = HashMap<Long, String>()
        query(
            Contacts.CONTENT_URI,
            arrayOf(Contacts._ID, Contacts.LOOKUP_KEY, Contacts.DISPLAY_NAME_PRIMARY),
            null, null, Contacts.SORT_KEY_PRIMARY,
        ) {
            keys[it.getLong(0)] = it.getString(1) ?: return@query
            entries[it.getLong(0)] = Entry(it.getString(2) ?: "")
        }
        query(
            Data.CONTENT_URI,
            arrayOf(
                Data.CONTACT_ID, Data.MIMETYPE,
                Data.DATA1, Data.DATA2, Data.DATA3, Data.DATA5, Data.DATA6,
            ),
            "${Data.MIMETYPE} IN (?,?,?,?,?)",
            arrayOf(
                Phone.CONTENT_ITEM_TYPE, Email.CONTENT_ITEM_TYPE, Im.CONTENT_ITEM_TYPE,
                Website.CONTENT_ITEM_TYPE, Event.CONTENT_ITEM_TYPE,
            ),
            null,
        ) {
            val entry = entries[it.getLong(0)] ?: return@query
            readRow(entry, it)
        }
        // Das kleine Bild für sich, damit die Zeilen oben klein bleiben.
        query(
            Data.CONTENT_URI, arrayOf(Data.CONTACT_ID, Photo.PHOTO),
            "${Data.MIMETYPE} = ? AND ${Photo.PHOTO} IS NOT NULL",
            arrayOf(Photo.CONTENT_ITEM_TYPE), null,
        ) {
            val entry = entries[it.getLong(0)] ?: return@query
            if (entry.thumbnail == null) entry.thumbnail = it.getBlob(1)
        }
        return entries.map { (id, entry) ->
            val account = accounts[id]
            mapOf(
                "id" to keys[id],
                "displayName" to entry.name,
                "phones" to entry.phones,
                "emails" to entry.emails,
                "socialProfiles" to entry.profiles,
                "urls" to entry.urls,
                "containerName" to (account?.label ?: ""),
                "containerType" to (account?.kind ?: ""),
                "thumbnail" to entry.thumbnail,
                "birthday" to entry.birthday,
            )
        }
    }

    private fun readRow(entry: Entry, row: Cursor) {
        val value = row.getString(2)?.trim() ?: return
        if (value.isEmpty()) return
        when (row.getString(1)) {
            Phone.CONTENT_ITEM_TYPE -> {
                // Dieselbe Nummer liegt oft in mehreren Konten eines Kontakts.
                if (entry.phones.any { samePhone(it["value"] ?: "", value) }) return
                val label = Phone.getTypeLabel(
                    context.resources, row.getInt(3), row.getString(4) ?: "",
                )
                entry.phones += mapOf("label" to label.toString(), "value" to value)
            }
            Email.CONTENT_ITEM_TYPE ->
                if (entry.emails.none { it.equals(value, ignoreCase = true) }) {
                    entry.emails += value
                }
            Im.CONTENT_ITEM_TYPE -> {
                val service = row.getString(6) ?: return
                val profile = mapOf("service" to service, "username" to value, "url" to "")
                if (profile !in entry.profiles) entry.profiles += profile
            }
            Website.CONTENT_ITEM_TYPE ->
                if (entry.urls.none { it["value"] == value }) {
                    entry.urls += mapOf("label" to (row.getString(4) ?: ""), "value" to value)
                }
            Event.CONTENT_ITEM_TYPE ->
                if (row.getInt(3) == Event.TYPE_BIRTHDAY && entry.birthday == null) {
                    entry.birthday = parseBirthday(value)
                }
        }
    }

    /** Je Kontakt das Konto, in das die App schreiben würde, sonst irgendeins. */
    private fun accountsByContact(): Map<Long, Account> {
        val map = HashMap<Long, Account>()
        query(
            RawContacts.CONTENT_URI,
            arrayOf(RawContacts.CONTACT_ID, RawContacts.ACCOUNT_NAME, RawContacts.ACCOUNT_TYPE),
            "${RawContacts.DELETED} = 0", null, RawContacts._ID,
        ) {
            val id = it.getLong(0)
            val account = Account(it.getString(1), it.getString(2))
            val known = map[id]
            if (known == null || (!isWritable(known) && isWritable(account))) map[id] = account
        }
        return map
    }

    /**
     * Alle beschreibbaren Konten, in denen schon Kontakte liegen, das mit den
     * meisten als Standard. Die Kontenliste selbst gibt Android nicht heraus.
     */
    private fun containers(): List<Map<String, Any>> {
        val counts = LinkedHashMap<Account, Int>()
        query(
            RawContacts.CONTENT_URI,
            arrayOf(RawContacts.ACCOUNT_NAME, RawContacts.ACCOUNT_TYPE),
            "${RawContacts.DELETED} = 0", null, null,
        ) {
            val account = Account(it.getString(0), it.getString(1))
            if (isWritable(account)) counts[account] = (counts[account] ?: 0) + 1
        }
        if (counts.isEmpty()) counts[Account(null, null)] = 0
        val sorted = counts.entries.sortedByDescending { it.value }.map { it.key }
        return sorted.mapIndexed { index, account ->
            mapOf(
                "id" to account.id,
                "name" to account.label,
                "type" to account.kind,
                "isDefault" to (index == 0),
            )
        }
    }

    // Schreiben

    private fun addToContact(id: String, payload: Map<String, Any?>): Int {
        val lookup = Uri.withAppendedPath(Contacts.CONTENT_LOOKUP_URI, Uri.encode(id))
        val contact = Contacts.lookupContact(resolver, lookup)
            ?: throw IllegalStateException("Kontakt nicht gefunden")
        val contactId = ContentUris.parseId(contact)
        var rawId: Long? = null
        query(
            RawContacts.CONTENT_URI,
            arrayOf(RawContacts._ID, RawContacts.ACCOUNT_NAME, RawContacts.ACCOUNT_TYPE),
            "${RawContacts.CONTACT_ID} = ? AND ${RawContacts.DELETED} = 0",
            arrayOf(contactId.toString()), RawContacts._ID,
        ) {
            if (rawId == null && isWritable(Account(it.getString(1), it.getString(2)))) {
                rawId = it.getLong(0)
            }
        }
        val target = rawId ?: throw IllegalStateException("Kontakt ist schreibgeschützt")
        val present = Entry("")
        query(
            Data.CONTENT_URI,
            arrayOf(
                Data.CONTACT_ID, Data.MIMETYPE,
                Data.DATA1, Data.DATA2, Data.DATA3, Data.DATA5, Data.DATA6,
            ),
            "${Data.CONTACT_ID} = ?", arrayOf(contactId.toString()), null,
        ) { readRow(present, it) }
        val rows = additions(present, payload)
        if (rows.isEmpty()) return 0
        val operations = rows.map { row ->
            insert(row).withValue(Data.RAW_CONTACT_ID, target).build()
        }
        resolver.applyBatch(ContactsContract.AUTHORITY, ArrayList(operations))
        return rows.size
    }

    private fun createContact(payload: Map<String, Any?>): String? {
        val parts = (payload["containerId"] as? String)
            ?.takeIf { it.isNotEmpty() && it != LOCAL_ID }?.split("|", limit = 2)
        val operations = arrayListOf(
            ContentProviderOperation.newInsert(RawContacts.CONTENT_URI)
                .withValue(RawContacts.ACCOUNT_TYPE, parts?.get(0))
                .withValue(RawContacts.ACCOUNT_NAME, parts?.getOrNull(1))
                .build(),
        )
        val rows = mutableListOf<Map<String, Any?>>()
        val given = payload["givenName"] as? String ?: ""
        val family = payload["familyName"] as? String ?: ""
        if (given.isNotEmpty() || family.isNotEmpty()) {
            rows += mapOf(
                Data.MIMETYPE to StructuredName.CONTENT_ITEM_TYPE,
                StructuredName.GIVEN_NAME to given,
                StructuredName.FAMILY_NAME to family,
            )
        }
        rows += additions(Entry(""), payload)
        rows.mapTo(operations) { row ->
            insert(row).withValueBackReference(Data.RAW_CONTACT_ID, 0).build()
        }
        val results = resolver.applyBatch(ContactsContract.AUTHORITY, operations)
        val raw = results[0].uri ?: return null
        val lookup = RawContacts.getContactLookupUri(resolver, raw) ?: return null
        // content://…/contacts/lookup/<Schlüssel>/<ID>
        return lookup.pathSegments.getOrNull(2)
    }

    private fun insert(row: Map<String, Any?>): ContentProviderOperation.Builder {
        val builder = ContentProviderOperation.newInsert(Data.CONTENT_URI)
        for ((column, value) in row) builder.withValue(column, value)
        return builder
    }

    /** Die Zeilen für alles aus [payload], was [present] noch nicht hat. */
    private fun additions(present: Entry, payload: Map<String, Any?>): List<Map<String, Any?>> {
        val rows = mutableListOf<Map<String, Any?>>()
        for (phone in strings(payload["phones"])) {
            if (present.phones.any { samePhone(it["value"] ?: "", phone) }) continue
            rows += mapOf(
                Data.MIMETYPE to Phone.CONTENT_ITEM_TYPE,
                Phone.NUMBER to phone,
                Phone.TYPE to Phone.TYPE_MOBILE,
            )
        }
        for (email in strings(payload["emails"])) {
            if (present.emails.any { it.equals(email, ignoreCase = true) }) continue
            rows += mapOf(
                Data.MIMETYPE to Email.CONTENT_ITEM_TYPE,
                Email.ADDRESS to email,
                Email.TYPE to Email.TYPE_HOME,
            )
        }
        for (profile in maps(payload["socialProfiles"])) {
            val service = profile["service"] as? String ?: ""
            val username = profile["username"] as? String ?: ""
            if (service.isEmpty() || username.isEmpty()) continue
            val known = present.profiles.any {
                it["service"].equals(service, ignoreCase = true) &&
                    it["username"].equals(username, ignoreCase = true)
            }
            if (known) continue
            rows += mapOf(
                Data.MIMETYPE to Im.CONTENT_ITEM_TYPE,
                Im.DATA to username,
                Im.TYPE to Im.TYPE_OTHER,
                Im.PROTOCOL to Im.PROTOCOL_CUSTOM,
                Im.CUSTOM_PROTOCOL to service,
            )
        }
        for (link in maps(payload["urls"])) {
            val url = link["value"] as? String ?: ""
            if (url.isEmpty() || present.urls.any { it["value"] == url }) continue
            rows += mapOf(
                Data.MIMETYPE to Website.CONTENT_ITEM_TYPE,
                Website.URL to url,
                Website.TYPE to Website.TYPE_CUSTOM,
                Website.LABEL to (link["label"] as? String ?: ""),
            )
        }
        return rows
    }

    private fun openContact(id: String): Boolean {
        val uri = Uri.withAppendedPath(Contacts.CONTENT_LOOKUP_URI, Uri.encode(id))
        return try {
            context.startActivity(
                Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            true
        } catch (_: android.content.ActivityNotFoundException) {
            false
        }
    }

    // Helfer

    private fun query(
        uri: Uri,
        columns: Array<String>,
        selection: String?,
        arguments: Array<String>?,
        order: String?,
        onRow: (Cursor) -> Unit,
    ) {
        resolver.query(uri, columns, selection, arguments, order)?.use {
            while (it.moveToNext()) onRow(it)
        }
    }

    private fun strings(value: Any?) = (value as? List<*>)?.filterIsInstance<String>().orEmpty()

    private fun maps(value: Any?) = (value as? List<*>)?.filterIsInstance<Map<*, *>>().orEmpty()

    companion object {
        private const val NAME = "com.deltastone.chat/contacts"
        private const val ASKED = "asked"
        private const val LOCAL_ID = "local"
        private val LOCAL_HINTS = listOf("phone", "local", "device")

        val PERMISSIONS = arrayOf(
            Manifest.permission.READ_CONTACTS,
            Manifest.permission.WRITE_CONTACTS,
        )

        /** Gleiche Nummer, wenn die letzten Ziffern übereinstimmen (wie in Swift). */
        private fun samePhone(a: String, b: String): Boolean {
            val x = a.filter { it.isDigit() }
            val y = b.filter { it.isDigit() }
            val count = minOf(x.length, y.length, 9)
            if (count < 6) return x == y
            return x.takeLast(count) == y.takeLast(count)
        }

        /** „1990-05-17“, „19900517“ oder ohne Jahr „--05-17“. */
        private fun parseBirthday(value: String): Map<String, Int>? {
            val match = Regex("""^(?:(\d{4})-?|--)(\d{2})-?(\d{2})""").find(value) ?: return null
            val (year, month, day) = match.destructured
            return buildMap {
                put("month", month.toInt())
                put("day", day.toInt())
                year.toIntOrNull()?.let { put("year", it) }
            }
        }
    }
}
