#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// Messenger: Tray-Symbol (StatusNotifierItem über libayatana-appindicator3)
// mit dem Menü, das am Mac am Dock-Symbol hängt (lib/utils/app_icon_menu.dart,
// AppIconMenu in macos/Runner/MainFlutterWindow.swift): „Fenster öffnen“,
// „Alles als gelesen markieren“, die ungelesenen Chats und „Beenden“.
//
// Kanal com.deltastone.chat/app_menu wie am Mac: `setItems` mit `rooms` und
// `labels`, `takePending` für eine Auswahl vom Kaltstart; eine Auswahl geht
// als `action` mit `read_all` oder `room:<id>` an Dart.
//
// Ohne libayatana-appindicator3 beim Bauen (HAVE_AYATANA_APPINDICATOR fehlt)
// gibt es kein Symbol: Der Kanal nimmt die Aufrufe still an und
// tray_icon_is_available() bleibt FALSE, Schließen beendet die App dann wie
// gewohnt.

typedef struct _TrayIcon TrayIcon;

typedef struct {
  // „Fenster öffnen“ und Auswahl eines Chats.
  void (*show_window)(gpointer user_data);
  // „Beenden“.
  void (*quit)(gpointer user_data);
  gpointer user_data;
} TrayIconCallbacks;

TrayIcon* tray_icon_new(FlBinaryMessenger* messenger,
                        const gchar* icon_path,
                        TrayIconCallbacks callbacks);

void tray_icon_free(TrayIcon* self);

// TRUE, solange ein StatusNotifierWatcher (Plasma, GNOME mit Erweiterung …)
// das Symbol zeigt. Nur dann darf Schließen das Fenster ausblenden, sonst
// gäbe es kein „Beenden“ mehr.
gboolean tray_icon_is_available(TrayIcon* self);

// Setzt das Bild (absoluter Pfad zu einer PNG-Datei), etwa das Saison-Symbol.
void tray_icon_set_icon(TrayIcon* self, const gchar* icon_path);

#endif  // RUNNER_TRAY_ICON_H_
