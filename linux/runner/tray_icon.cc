#include "tray_icon.h"

#include <cstring>
#include <map>
#include <string>
#include <vector>

#ifdef HAVE_AYATANA_APPINDICATOR
#include <libayatana-appindicator/app-indicator.h>
#endif

namespace {

struct MenuRoom {
  std::string id;
  std::string title;
  int64_t count;
};

}  // namespace

struct _TrayIcon {
  FlMethodChannel* channel = nullptr;
  TrayIconCallbacks callbacks = {};
  std::vector<MenuRoom> rooms;
  std::map<std::string, std::string> labels;
  // Auswahl, bevor Dart mit takePending bereit ist (Kaltstart).
  std::string pending;
  bool ready = false;
#ifdef HAVE_AYATANA_APPINDICATOR
  AppIndicator* indicator = nullptr;
  gboolean connected = FALSE;
#endif
};

namespace {

#ifdef HAVE_AYATANA_APPINDICATOR

// So viele Chats zeigt das Menü höchstens, wie das Dock-Menü am Mac
// (AppIconMenu.maxRooms); den Rest fasst `more` zusammen.
constexpr size_t kMaxRooms = 15;

// Meldet eine Auswahl an Dart (`read_all`, `room:<id>`); bis Dart bereit ist,
// wartet sie auf takePending. Ein Chat holt vorher das Fenster nach vorn.
void send_action(TrayIcon* self, const std::string& action, bool show) {
  if (show) self->callbacks.show_window(self->callbacks.user_data);
  if (self->ready) {
    g_autoptr(FlValue) args = fl_value_new_string(action.c_str());
    fl_method_channel_invoke_method(self->channel, "action", args, nullptr,
                                    nullptr, nullptr);
  } else {
    self->pending = action;
  }
}

// Texte, bis Dart nach dem ersten Sync die Übersetzungen schickt (`labels`),
// wie am Mac Runner/Localizable.xcstrings: Deutsch oder Englisch nach der
// Sprache des Systems.
bool system_is_german() {
  const gchar* const* names = g_get_language_names();
  return names != nullptr && names[0] != nullptr &&
         g_str_has_prefix(names[0], "de");
}

std::string label(TrayIcon* self, const char* key) {
  auto it = self->labels.find(key);
  if (it != self->labels.end() && !it->second.empty()) return it->second;
  const bool de = system_is_german();
  if (strcmp(key, "openWindow") == 0) return de ? "Fenster öffnen" : "Open window";
  if (strcmp(key, "readAll") == 0) {
    return de ? "Alles als gelesen markieren" : "Mark all as read";
  }
  if (strcmp(key, "unread") == 0) return de ? "Ungelesen" : "Unread";
  if (strcmp(key, "quit") == 0) return de ? "Beenden" : "Quit";
  return "";
}

// Menüs über D-Bus (dbusmenu) deuten „_“ als Tastenkürzel; Namen von Chats
// sollen es wörtlich zeigen.
std::string escape_mnemonic(const std::string& text) {
  std::string out;
  out.reserve(text.size());
  for (char c : text) {
    if (c == '_') out += '_';
    out += c;
  }
  return out;
}

GtkWidget* add_item(GtkWidget* menu, const std::string& text,
                    bool sensitive) {
  GtkWidget* item =
      gtk_menu_item_new_with_mnemonic(escape_mnemonic(text).c_str());
  gtk_widget_set_sensitive(item, sensitive);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), item);
  return item;
}

void add_separator(GtkWidget* menu) {
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
}

void on_open_window(GtkMenuItem* item, gpointer user_data) {
  TrayIcon* self = static_cast<TrayIcon*>(user_data);
  self->callbacks.show_window(self->callbacks.user_data);
}

void on_read_all(GtkMenuItem* item, gpointer user_data) {
  send_action(static_cast<TrayIcon*>(user_data), "read_all", false);
}

void on_room(GtkMenuItem* item, gpointer user_data) {
  const gchar* id =
      static_cast<const gchar*>(g_object_get_data(G_OBJECT(item), "room-id"));
  if (id == nullptr) return;
  send_action(static_cast<TrayIcon*>(user_data), std::string("room:") + id,
              true);
}

void on_quit(GtkMenuItem* item, gpointer user_data) {
  TrayIcon* self = static_cast<TrayIcon*>(user_data);
  self->callbacks.quit(self->callbacks.user_data);
}

// Baut das Menü neu, wie AppIconMenu.dockMenu() am Mac, dazu oben „Fenster
// öffnen“ und unten „Beenden“.
void rebuild_menu(TrayIcon* self) {
  GtkWidget* menu = gtk_menu_new();

  GtkWidget* open = add_item(menu, label(self, "openWindow"), true);
  g_signal_connect(open, "activate", G_CALLBACK(on_open_window), self);
  add_separator(menu);

  GtkWidget* read_all =
      add_item(menu, label(self, "readAll"), !self->rooms.empty());
  g_signal_connect(read_all, "activate", G_CALLBACK(on_read_all), self);

  if (!self->rooms.empty()) {
    add_separator(menu);
    add_item(menu, label(self, "unread"), false);
    size_t shown = 0;
    for (const MenuRoom& room : self->rooms) {
      if (shown++ == kMaxRooms) break;
      g_autofree gchar* text = g_strdup_printf(
          "%s (%" G_GINT64_FORMAT ")", room.title.c_str(), room.count);
      GtkWidget* item = add_item(menu, text, true);
      g_object_set_data_full(G_OBJECT(item), "room-id",
                             g_strdup(room.id.c_str()), g_free);
      g_signal_connect(item, "activate", G_CALLBACK(on_room), self);
    }
    if (self->rooms.size() > kMaxRooms) {
      std::string more = label(self, "more");
      if (more.empty()) {
        g_autofree gchar* text =
            g_strdup_printf("… +%zu", self->rooms.size() - kMaxRooms);
        more = text;
      }
      add_item(menu, more, false);
    }
  }

  add_separator(menu);
  GtkWidget* quit = add_item(menu, label(self, "quit"), true);
  g_signal_connect(quit, "activate", G_CALLBACK(on_quit), self);

  gtk_widget_show_all(menu);
  app_indicator_set_menu(self->indicator, GTK_MENU(menu));
  // Mittelklick aufs Symbol öffnet das Fenster.
  app_indicator_set_secondary_activate_target(self->indicator, open);
}

void on_connection_changed(AppIndicator* indicator, gboolean connected,
                           gpointer user_data) {
  static_cast<TrayIcon*>(user_data)->connected = connected;
}

#endif  // HAVE_AYATANA_APPINDICATOR

// `setItems` wie am Mac: `rooms` (je `id`, `title`, `count`) und `labels`.
void set_items(TrayIcon* self, FlValue* args) {
  self->rooms.clear();
  self->labels.clear();
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return;
  FlValue* rooms = fl_value_lookup_string(args, "rooms");
  if (rooms != nullptr && fl_value_get_type(rooms) == FL_VALUE_TYPE_LIST) {
    for (size_t i = 0; i < fl_value_get_length(rooms); i++) {
      FlValue* item = fl_value_get_list_value(rooms, i);
      if (fl_value_get_type(item) != FL_VALUE_TYPE_MAP) continue;
      FlValue* id = fl_value_lookup_string(item, "id");
      if (id == nullptr || fl_value_get_type(id) != FL_VALUE_TYPE_STRING) {
        continue;
      }
      FlValue* title = fl_value_lookup_string(item, "title");
      FlValue* count = fl_value_lookup_string(item, "count");
      self->rooms.push_back(
          {fl_value_get_string(id),
           title != nullptr && fl_value_get_type(title) == FL_VALUE_TYPE_STRING
               ? fl_value_get_string(title)
               : fl_value_get_string(id),
           count != nullptr && fl_value_get_type(count) == FL_VALUE_TYPE_INT
               ? fl_value_get_int(count)
               : 1});
    }
  }
  FlValue* labels = fl_value_lookup_string(args, "labels");
  if (labels != nullptr && fl_value_get_type(labels) == FL_VALUE_TYPE_MAP) {
    for (size_t i = 0; i < fl_value_get_length(labels); i++) {
      FlValue* key = fl_value_get_map_key(labels, i);
      FlValue* value = fl_value_get_map_value(labels, i);
      if (fl_value_get_type(key) == FL_VALUE_TYPE_STRING &&
          fl_value_get_type(value) == FL_VALUE_TYPE_STRING) {
        self->labels[fl_value_get_string(key)] = fl_value_get_string(value);
      }
    }
  }
}

void method_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                    gpointer user_data) {
  TrayIcon* self = static_cast<TrayIcon*>(user_data);
  const gchar* method = fl_method_call_get_name(call);
  if (strcmp(method, "setItems") == 0) {
    set_items(self, fl_method_call_get_args(call));
#ifdef HAVE_AYATANA_APPINDICATOR
    rebuild_menu(self);
#endif
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else if (strcmp(method, "takePending") == 0) {
    self->ready = true;
    g_autoptr(FlValue) result = self->pending.empty()
                                    ? fl_value_new_null()
                                    : fl_value_new_string(self->pending.c_str());
    self->pending.clear();
    fl_method_call_respond_success(call, result, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

}  // namespace

TrayIcon* tray_icon_new(FlBinaryMessenger* messenger,
                        const gchar* icon_path,
                        TrayIconCallbacks callbacks) {
  TrayIcon* self = new TrayIcon();
  self->callbacks = callbacks;
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(
      messenger, "com.deltastone.chat/app_menu", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_call_cb,
                                            self, nullptr);
#ifdef HAVE_AYATANA_APPINDICATOR
  // g_object_new statt app_indicator_new: das ist in neueren Versionen als
  // veraltet markiert, und der Runner baut mit -Werror.
  self->indicator = APP_INDICATOR(g_object_new(
      APP_INDICATOR_TYPE, "id", APPLICATION_ID, "category",
      "ApplicationStatus", "icon-name", icon_path != nullptr ? icon_path : "",
      nullptr));
  app_indicator_set_title(self->indicator, "Omnigram");
  g_signal_connect(self->indicator, APP_INDICATOR_SIGNAL_CONNECTION_CHANGED,
                   G_CALLBACK(on_connection_changed), self);
  // Angemeldet wird das Symbol erst mit einem Menü.
  rebuild_menu(self);
  app_indicator_set_status(self->indicator, APP_INDICATOR_STATUS_ACTIVE);
#endif
  return self;
}

void tray_icon_free(TrayIcon* self) {
  if (self == nullptr) return;
  fl_method_channel_set_method_call_handler(self->channel, nullptr, nullptr,
                                            nullptr);
  g_clear_object(&self->channel);
#ifdef HAVE_AYATANA_APPINDICATOR
  g_signal_handlers_disconnect_by_data(self->indicator, self);
  g_clear_object(&self->indicator);
#endif
  delete self;
}

gboolean tray_icon_is_available(TrayIcon* self) {
#ifdef HAVE_AYATANA_APPINDICATOR
  return self != nullptr && self->connected;
#else
  return FALSE;
#endif
}

void tray_icon_set_icon(TrayIcon* self, const gchar* icon_path) {
#ifdef HAVE_AYATANA_APPINDICATOR
  if (self == nullptr || icon_path == nullptr) return;
  app_indicator_set_icon_full(self->indicator, icon_path, "Omnigram");
#endif
}
