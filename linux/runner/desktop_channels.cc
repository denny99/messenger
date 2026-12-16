#include "desktop_channels.h"

#include <cstring>
#include <string>
#include <vector>

#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "tray_icon.h"

namespace {

// Schemata der Links, die an Dart gehen; der Router in
// lib/widgets/fluffy_chat_app.dart leitet beide weiter. Nicht dabei:
// http(s) und com.deltastone.chat-dev.auth (die Anmeldung per SSO läuft
// unter Linux über http://localhost:3001, siehe calc_redirect_url.dart).
const char* const kLinkSchemes[] = {"matrix", "com.deltastone.chat-dev"};

// So lange nach einem Klick auf eine Mitteilung gilt ihr Token für `show`.
constexpr gint64 kNotificationTokenLifetimeUs = 10 * G_USEC_PER_SEC;

struct SharedFile {
  std::string path;
  std::string mime_type;
};

bool is_link_scheme(const gchar* scheme) {
  if (scheme == nullptr) return false;
  for (const char* known : kLinkSchemes) {
    if (g_ascii_strcasecmp(scheme, known) == 0) return true;
  }
  return false;
}

}  // namespace

struct _DesktopChannels {
  GApplication* application = nullptr;
  GtkWindow* window = nullptr;
  TrayIcon* tray = nullptr;
  FlMethodChannel* window_channel = nullptr;
  FlMethodChannel* links_channel = nullptr;
  FlMethodChannel* share_channel = nullptr;
  FlMethodChannel* icon_channel = nullptr;
  std::string icon_dir;

  std::vector<std::string> pending_links;
  bool links_ready = false;
  std::vector<SharedFile> shared_files;
  bool share_ready = false;

  // Token aus dem Signal ActivationToken des Mitteilungsdienstes.
  GDBusConnection* session_bus = nullptr;
  guint token_subscription = 0;
  std::string notification_token;
  gint64 notification_token_time = 0;
};

namespace {

// <Bundle>/data/icons, dort legt linux/CMakeLists.txt die Symbole ab.
std::string bundle_icon_dir() {
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe == nullptr) return "";
  g_autofree gchar* dir = g_path_get_dirname(exe);
  g_autofree gchar* icons = g_build_filename(dir, "data", "icons", nullptr);
  return icons;
}

// Bild des Symbols: das normale oder das der Saison; leer, wenn es fehlt.
std::string icon_path(DesktopChannels* self, const gchar* season) {
  if (self->icon_dir.empty()) return "";
  g_autofree gchar* name = season == nullptr
                               ? g_strdup("app_icon.png")
                               : g_strdup_printf("season-%s.png", season);
  g_autofree gchar* path =
      g_build_filename(self->icon_dir.c_str(), name, nullptr);
  if (!g_file_test(path, G_FILE_TEST_IS_REGULAR)) return "";
  return path;
}

void set_window_icon(DesktopChannels* self, const std::string& path) {
  // Wirkt nur unter X11; unter Wayland nimmt der Compositor das Symbol aus
  // der Desktop-Datei zur app_id.
  g_autoptr(GError) error = nullptr;
  if (!gtk_window_set_icon_from_file(self->window, path.c_str(), &error)) {
    g_warning("Fenstersymbol nicht gesetzt: %s", error->message);
  }
}

void on_notification_activation_token(GDBusConnection* connection,
                                      const gchar* sender_name,
                                      const gchar* object_path,
                                      const gchar* interface_name,
                                      const gchar* signal_name,
                                      GVariant* parameters,
                                      gpointer user_data) {
  DesktopChannels* self = static_cast<DesktopChannels*>(user_data);
  if (!g_variant_is_of_type(parameters, G_VARIANT_TYPE("(us)"))) return;
  const gchar* token = nullptr;
  g_variant_get(parameters, "(u&s)", nullptr, &token);
  self->notification_token = token != nullptr ? token : "";
  self->notification_token_time = g_get_monotonic_time();
}

void deliver_links(DesktopChannels* self) {
  if (!self->links_ready) return;
  for (const std::string& link : self->pending_links) {
    g_autoptr(FlValue) args = fl_value_new_string(link.c_str());
    fl_method_channel_invoke_method(self->links_channel, "open", args, nullptr,
                                    nullptr, nullptr);
  }
  self->pending_links.clear();
}

void window_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                    gpointer user_data) {
  DesktopChannels* self = static_cast<DesktopChannels*>(user_data);
  if (strcmp(fl_method_call_get_name(call), "show") == 0) {
    desktop_channels_present(self);
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

// Wie MessengerLinks am Mac: takePending liefert die Links vom Kaltstart,
// danach gehen neue sofort als `open` an Dart.
void links_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                   gpointer user_data) {
  DesktopChannels* self = static_cast<DesktopChannels*>(user_data);
  if (strcmp(fl_method_call_get_name(call), "takePending") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  self->links_ready = true;
  g_autoptr(FlValue) result = fl_value_new_list();
  for (const std::string& link : self->pending_links) {
    fl_value_append_take(result, fl_value_new_string(link.c_str()));
  }
  self->pending_links.clear();
  fl_method_call_respond_success(call, result, nullptr);
}

// Wie SharedItems am Mac: Einträge mit `type` file, `path` und `mimeType`
// (sharedMediaFilesOf in lib/utils/mac_share_inbox.dart).
void share_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                   gpointer user_data) {
  DesktopChannels* self = static_cast<DesktopChannels*>(user_data);
  if (strcmp(fl_method_call_get_name(call), "takeSharedItems") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  self->share_ready = true;
  g_autoptr(FlValue) result = fl_value_new_list();
  for (const SharedFile& file : self->shared_files) {
    FlValue* entry = fl_value_new_map();
    fl_value_set_string_take(entry, "type", fl_value_new_string("file"));
    fl_value_set_string_take(entry, "path",
                             fl_value_new_string(file.path.c_str()));
    if (!file.mime_type.empty()) {
      fl_value_set_string_take(entry, "mimeType",
                               fl_value_new_string(file.mime_type.c_str()));
    }
    fl_value_append_take(result, entry);
  }
  self->shared_files.clear();
  fl_method_call_respond_success(call, result, nullptr);
}

// Wie registerSeasonIconChannel am Mac: Name der Saison oder null für das
// normale Symbol; Bilder aus assets/logo/seasons/gen.py (Mac-Form).
void icon_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                  gpointer user_data) {
  DesktopChannels* self = static_cast<DesktopChannels*>(user_data);
  if (strcmp(fl_method_call_get_name(call), "setSeasonIcon") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(call);
  const gchar* season =
      args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING
          ? fl_value_get_string(args)
          : nullptr;
  std::string path = icon_path(self, season);
  if (path.empty()) {
    fl_method_call_respond_error(call, "unknown_season", season, nullptr,
                                 nullptr);
    return;
  }
  set_window_icon(self, path);
  tray_icon_set_icon(self->tray, path.c_str());
  g_autoptr(FlValue) result = fl_value_new_bool(TRUE);
  fl_method_call_respond_success(call, result, nullptr);
}

FlMethodChannel* new_channel(FlBinaryMessenger* messenger, const gchar* name,
                             FlMethodChannelMethodCallHandler handler,
                             DesktopChannels* self) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel =
      fl_method_channel_new(messenger, name, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, handler, self, nullptr);
  return channel;
}

void tray_show_window(gpointer user_data) {
  desktop_channels_present(static_cast<DesktopChannels*>(user_data));
}

void tray_quit(gpointer user_data) {
  g_application_quit(static_cast<DesktopChannels*>(user_data)->application);
}

}  // namespace

DesktopChannels* desktop_channels_new(GApplication* application,
                                      GtkWindow* window,
                                      FlView* view) {
  DesktopChannels* self = new DesktopChannels();
  self->application = application;
  self->window = window;
  self->icon_dir = bundle_icon_dir();

  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  self->window_channel = new_channel(messenger, "com.deltastone.chat/window",
                                     window_call_cb, self);
  self->links_channel = new_channel(messenger, "com.deltastone.chat/links",
                                    links_call_cb, self);
  self->share_channel = new_channel(messenger, "com.deltastone.chat/share",
                                    share_call_cb, self);
  self->icon_channel = new_channel(messenger, "com.deltastone.chat/app_icon",
                                   icon_call_cb, self);

  std::string icon = icon_path(self, nullptr);
  if (!icon.empty()) set_window_icon(self, icon);
  TrayIconCallbacks callbacks = {tray_show_window, tray_quit, self};
  self->tray =
      tray_icon_new(messenger, icon.empty() ? nullptr : icon.c_str(), callbacks);

  // Plasma schickt beim Klick auf eine Mitteilung vor ActionInvoked ein
  // Aktivierungs-Token (Notifications-Spezifikation 1.2). Die Mitteilungen
  // verschickt Dart (flutter_local_notifications), das Token braucht aber
  // erst `show` hier.
  self->session_bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (self->session_bus != nullptr) {
    self->token_subscription = g_dbus_connection_signal_subscribe(
        self->session_bus, nullptr, "org.freedesktop.Notifications",
        "ActivationToken", "/org/freedesktop/Notifications", nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE, on_notification_activation_token, self,
        nullptr);
  }
  return self;
}

void desktop_channels_free(DesktopChannels* self) {
  if (self == nullptr) return;
  if (self->token_subscription != 0) {
    g_dbus_connection_signal_unsubscribe(self->session_bus,
                                         self->token_subscription);
  }
  g_clear_object(&self->session_bus);
  tray_icon_free(self->tray);
  for (FlMethodChannel** channel :
       {&self->window_channel, &self->links_channel, &self->share_channel,
        &self->icon_channel}) {
    fl_method_channel_set_method_call_handler(*channel, nullptr, nullptr,
                                              nullptr);
    g_clear_object(channel);
  }
  delete self;
}

gboolean desktop_channels_hide_on_close(DesktopChannels* self) {
  return self != nullptr && tray_icon_is_available(self->tray);
}

// Messenger: Unter Wayland bekommt ein ausgeblendetes Fenster beim Zeigen eine
// neue Fläche, und die FlView zeichnet nichts hinein, bis sich ihre Größe
// ändert (das Fenster blieb schwarz; erzwungene Frames aus Dart halfen nicht).
// Darum kurz nach dem Zeigen den unteren Rand der View um ein Pixel ändern und
// zurücksetzen: zwei Größenwechsel, auch bei maximiertem Fenster.
static gboolean nudge_view_reset(gpointer user_data) {
  gtk_widget_set_margin_bottom(GTK_WIDGET(user_data), 0);
  g_object_unref(user_data);
  return G_SOURCE_REMOVE;
}

static gboolean nudge_view(gpointer user_data) {
  gtk_widget_set_margin_bottom(GTK_WIDGET(user_data), 1);
  g_timeout_add(80, nudge_view_reset, user_data);
  return G_SOURCE_REMOVE;
}

static void redraw_after_show(GtkWindow* window) {
  GtkWidget* view = gtk_bin_get_child(GTK_BIN(window));
  if (view == nullptr) return;
  g_timeout_add(120, nudge_view, g_object_ref(view));
}

void desktop_channels_present(DesktopChannels* self) {
  const gboolean was_hidden = !gtk_widget_get_visible(GTK_WIDGET(self->window));
  if (!self->notification_token.empty() &&
      g_get_monotonic_time() - self->notification_token_time <
          kNotificationTokenLifetimeUs) {
    desktop_channels_use_activation_token(self->notification_token.c_str());
  }
  self->notification_token.clear();
  gtk_window_present(self->window);
  if (was_hidden) redraw_after_show(self->window);
}

void desktop_channels_open(DesktopChannels* self, GFile** files,
                           gint n_files) {
  bool new_files = false;
  for (gint i = 0; i < n_files; i++) {
    g_autofree gchar* scheme = g_file_get_uri_scheme(files[i]);
    if (is_link_scheme(scheme)) {
      g_autofree gchar* uri = g_file_get_uri(files[i]);
      self->pending_links.push_back(uri);
      continue;
    }
    g_autofree gchar* path = g_file_get_path(files[i]);
    if (path == nullptr || !g_file_test(path, G_FILE_TEST_IS_REGULAR)) {
      g_autofree gchar* uri = g_file_get_uri(files[i]);
      g_message("Nicht geöffnet (weder Link noch Datei): %s", uri);
      continue;
    }
    g_autofree gchar* content_type =
        g_content_type_guess(path, nullptr, 0, nullptr);
    g_autofree gchar* mime_type =
        content_type != nullptr ? g_content_type_get_mime_type(content_type)
                                : nullptr;
    self->shared_files.push_back(
        {path, mime_type != nullptr ? mime_type : ""});
    new_files = true;
  }
  desktop_channels_present(self);
  deliver_links(self);
  if (new_files && self->share_ready) {
    fl_method_channel_invoke_method(self->share_channel, "shared", nullptr,
                                    nullptr, nullptr, nullptr);
  }
}

gboolean desktop_channels_is_open_argument(const gchar* argument) {
  if (argument == nullptr || argument[0] == '\0' || argument[0] == '-') {
    return FALSE;
  }
  g_autofree gchar* scheme = g_uri_parse_scheme(argument);
  if (scheme != nullptr) {
    return is_link_scheme(scheme) || g_ascii_strcasecmp(scheme, "file") == 0;
  }
  return g_file_test(argument, G_FILE_TEST_IS_REGULAR);
}

void desktop_channels_use_activation_token(const gchar* token) {
  if (token == nullptr || token[0] == '\0') return;
  GdkDisplay* display = gdk_display_get_default();
  if (display == nullptr) return;
#ifdef GDK_WINDOWING_WAYLAND
  if (GDK_IS_WAYLAND_DISPLAY(display)) {
    gdk_wayland_display_set_startup_notification_id(display, token);
    return;
  }
#endif
#ifdef GDK_WINDOWING_X11
  if (GDK_IS_X11_DISPLAY(display)) {
    gdk_x11_display_set_startup_notification_id(display, token);
  }
#endif
}

gchar* desktop_channels_take_launch_token(void) {
  const gchar* activation = g_getenv("XDG_ACTIVATION_TOKEN");
  const gchar* startup = g_getenv("DESKTOP_STARTUP_ID");
  gchar* token = g_strdup(activation != nullptr && activation[0] != '\0'
                              ? activation
                              : startup);
  // Kinder (Browser, Dateimanager) sollen das Token nicht erben.
  g_unsetenv("XDG_ACTIVATION_TOKEN");
  if (token != nullptr && token[0] != '\0') {
    g_setenv("DESKTOP_STARTUP_ID", token, TRUE);
  }
  return token;
}
