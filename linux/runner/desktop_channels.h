#ifndef RUNNER_DESKTOP_CHANNELS_H_
#define RUNNER_DESKTOP_CHANNELS_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// Messenger: Verhalten am Desktop wie am Mac (macos/Runner/MainFlutterWindow.swift).
//
// - com.deltastone.chat/window `show`: Fenster zeigen und fokussieren
//   (lib/utils/app_window.dart, Klick auf eine Mitteilung).
// - com.deltastone.chat/links: matrix:- und com.deltastone.chat-dev:-Links
//   aus GApplication::open (`open`, `takePending` für den Kaltstart;
//   lib/contacts/messenger_links.dart).
// - com.deltastone.chat/share `takeSharedItems`: lokale Dateien aus
//   GApplication::open, etwa „Öffnen mit“ in Dolphin
//   (lib/utils/mac_share_inbox.dart).
// - com.deltastone.chat/app_icon `setSeasonIcon`: Saison-Symbol im Tray und
//   (nur X11) am Fenster (lib/seasons/season_icon.dart).
// - Tray-Symbol mit Menü (tray_icon.h); solange es sichtbar ist, blendet
//   Schließen das Fenster nur aus.

typedef struct _DesktopChannels DesktopChannels;

// Vor dem ersten Zeigen des Fensters aufrufen.
DesktopChannels* desktop_channels_new(GApplication* application,
                                      GtkWindow* window,
                                      FlView* view);

void desktop_channels_free(DesktopChannels* self);

// TRUE: Schließen soll das Fenster nur ausblenden (das Tray-Symbol ist
// sichtbar und bietet „Fenster öffnen“ und „Beenden“).
gboolean desktop_channels_hide_on_close(DesktopChannels* self);

// Zeigt das Fenster und gibt ihm den Fokus.
void desktop_channels_present(DesktopChannels* self);

// Dateien und Links aus GApplication::open; holt das Fenster nach vorn.
void desktop_channels_open(DesktopChannels* self, GFile** files, gint n_files);

// TRUE, wenn ein Argument der Kommandozeile an GApplication::open gehen soll:
// ein Link der App, eine file://-URI oder eine vorhandene Datei.
gboolean desktop_channels_is_open_argument(const gchar* argument);

// Aktivierungs-Token (xdg-activation unter Wayland, Startup-ID unter X11)
// für das nächste desktop_channels_present. Ohne gültiges Token gibt KWin
// einem Fenster keinen Fokus, sondern lässt nur den Eintrag in der Leiste
// blinken.
void desktop_channels_use_activation_token(const gchar* token);

// Holt das Token des Starters aus der Umgebung (XDG_ACTIVATION_TOKEN, sonst
// DESKTOP_STARTUP_ID). Setzt DESKTOP_STARTUP_ID, damit GTK 3 (kennt nur
// diese Variable) es einer laufenden Instanz mitgibt. Rückgabe mit g_free.
gchar* desktop_channels_take_launch_token(void);

#endif  // RUNNER_DESKTOP_CHANNELS_H_
