#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"
#include "runner/desktop_channels.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // Messenger: das eine Fenster der App. Schließen blendet es nur aus
  // (solange das Tray-Symbol da ist), ein neuer Aufruf holt es zurück.
  GtkWindow* window;
  DesktopChannels* desktop;
  // Aktivierungs-Token des Starters für das erste Zeigen des Fensters.
  gchar* launch_token;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Messenger: Schließen blendet das Fenster nur aus, wie am Mac, wo die App im
// Dock bleibt; Sync und Mitteilungen laufen weiter. Beenden geht über das
// Tray-Menü. Ohne Tray-Symbol bleibt es beim Beenden. Dieser Handler muss vor
// dem der FlView laufen (die fragt Flutter, ob die App enden darf), darum
// hängt er am Fenster, bevor die View es zu sehen bekommt.
static gboolean my_application_window_delete_event(GtkWidget* widget,
                                                   GdkEvent* event,
                                                   gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (!desktop_channels_hide_on_close(self->desktop)) return FALSE;
  gtk_widget_hide(widget);
  return TRUE;
}

// Messenger: Strg+W schließt das Fenster wie der Knopf in der Titelleiste
// (Cmd-W am Mac), mit Tray-Symbol also nur ausblenden.
static gboolean my_application_close_accel(GtkAccelGroup* group,
                                           GObject* acceleratable,
                                           guint keyval,
                                           GdkModifierType modifier,
                                           gpointer user_data) {
  gtk_window_close(GTK_WINDOW(acceleratable));
  return TRUE;
}

// Messenger: legt das Fenster beim ersten activate/open an (vorher war das
// activate selbst; mit einer einzigen Instanz kommt activate öfter).
static void my_application_create_window(MyApplication* self) {
  GApplication* application = G_APPLICATION(self);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  g_signal_connect(window, "delete-event",
                   G_CALLBACK(my_application_window_delete_event), self);
  GtkAccelGroup* accels = gtk_accel_group_new();
  gtk_accel_group_connect(accels, GDK_KEY_w, GDK_CONTROL_MASK,
                          (GtkAccelFlags)0,
                          g_cclosure_new(G_CALLBACK(my_application_close_accel),
                                         nullptr, nullptr));
  gtk_window_add_accel_group(window, accels);
  g_object_unref(accels);

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
  // Lines added to the template start
  // Please re-add these lines after updating the linux build files
  // If the user explicitly requests to disable the header bar, switch back to 
  // using a traditional title bar
  const gchar* gtk_csd_env = g_getenv("GTK_CSD");
  if (gtk_csd_env != nullptr && g_strcmp0(gtk_csd_env, "1") != 0)
    use_header_bar = FALSE;
  // Lines added to the template end
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
      // Lines added to the template start
      // Please re-add these lines after updating the linux build files
      // Disable libhandy here, otherwise the close button disappears on KDE X11
      g_setenv("GTK_CSD", "0", TRUE);
      // Lines added to the template end
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Omnigram");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "Omnigram");
  }

  gtk_window_set_default_size(window, 864, 720);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  self->desktop = desktop_channels_new(application, window, view);

  gtk_widget_show(GTK_WIDGET(view));
  gtk_widget_grab_focus(GTK_WIDGET(view));
  // Gezeigt wird das Fenster von activate/open (desktop_channels_present),
  // mit dem Token des Starters, damit es auch unter Wayland den Fokus bekommt.
  desktop_channels_use_activation_token(self->launch_token);
  g_clear_pointer(&self->launch_token, g_free);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window == nullptr) my_application_create_window(self);
  desktop_channels_present(self->desktop);
}

// Messenger: Implements GApplication::open. Links (matrix:, Schema der App)
// und Dateien aus der Kommandozeile, auch von einem zweiten Aufruf.
static void my_application_open(GApplication* application, GFile** files,
                                gint n_files, const gchar* hint) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window == nullptr) my_application_create_window(self);
  desktop_channels_open(self->desktop, files, n_files);
}

// Messenger: Implements GApplication::before_emit. Ein zweiter Aufruf bringt
// das Token seines Starters mit; GTK 3 setzt es unter Wayland selbst, hier
// zur Sicherheit noch einmal (auch für "activation-token").
static void my_application_before_emit(GApplication* application,
                                       GVariant* platform_data) {
  G_APPLICATION_CLASS(my_application_parent_class)
      ->before_emit(application, platform_data);
  const gchar* token = nullptr;
  if (g_variant_lookup(platform_data, "activation-token", "&s", &token) ||
      g_variant_lookup(platform_data, "desktop-startup-id", "&s", &token)) {
    desktop_channels_use_activation_token(token);
  }
}

// Implements GApplication::local_command_line.
// Messenger: Es gibt nur eine Instanz. Ein zweiter Aufruf (Binary, Desktop-
// Eintrag, Link, „Öffnen mit“) reicht Links und Dateien über D-Bus an die
// laufende weiter (open) oder holt nur ihr Fenster nach vorn (activate) und
// endet dann.
static gboolean my_application_local_command_line(GApplication* application, gchar*** arguments, int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  self->launch_token = desktop_channels_take_launch_token();

  // Links und Dateien gehen an open, der Rest wie bisher an Dart.
  g_autoptr(GPtrArray) files = g_ptr_array_new_with_free_func(g_object_unref);
  g_autoptr(GPtrArray) dart_arguments = g_ptr_array_new();
  for (gchar** argument = *arguments + 1; *argument != nullptr; argument++) {
    if (desktop_channels_is_open_argument(*argument)) {
      g_ptr_array_add(files, g_file_new_for_commandline_arg(*argument));
    } else {
      g_ptr_array_add(dart_arguments, *argument);
    }
  }
  g_ptr_array_add(dart_arguments, nullptr);
  self->dart_entrypoint_arguments =
      g_strdupv(reinterpret_cast<gchar**>(dart_arguments->pdata));

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
     g_warning("Failed to register: %s", error->message);
     *exit_status = 1;
     return TRUE;
  }

  if (files->len > 0) {
    g_application_open(application, reinterpret_cast<GFile**>(files->pdata),
                       static_cast<gint>(files->len), "");
  } else {
    g_application_activate(application);
  }
  // Das Token ist jetzt verbraucht (GTK hat es gelesen oder mitgeschickt).
  g_unsetenv("DESKTOP_STARTUP_ID");
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  //MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  //MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->desktop, desktop_channels_free);
  g_clear_pointer(&self->launch_token, g_free);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
  G_APPLICATION_CLASS(klass)->before_emit = my_application_before_emit;
  G_APPLICATION_CLASS(klass)->local_command_line = my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Messenger: GTK 3 nimmt unter Wayland den Programmnamen als app_id, sonst
  // hieße das Fenster „messenger“ (Name der Datei). KDE ordnet es dann nicht
  // der Desktop-Datei com.deltastone.chat-dev.desktop zu: falsches Symbol in
  // der Kontrollleiste, und die Zahl der ungelesenen Chats landet nirgends.
  g_set_prgname(APPLICATION_ID);
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     // Messenger: eine Instanz statt
                                     // NON_UNIQUE (zwei Fenster auf derselben
                                     // Datenbank), dazu Links und Dateien.
                                     "flags", G_APPLICATION_HANDLES_OPEN,
                                     nullptr));
}
