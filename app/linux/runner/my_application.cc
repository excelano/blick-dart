// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  GtkWindow* window;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// The desktop's colour scheme, read through the XDG settings portal: GTK 3
// draws the window's title bar dark only when asked for its dark variant.
static void apply_color_scheme(GVariant* value) {
  if (value == nullptr || !g_variant_is_of_type(value, G_VARIANT_TYPE_UINT32)) {
    return;
  }
  GtkSettings* settings = gtk_settings_get_default();
  g_autofree gchar* theme = nullptr;
  g_object_get(settings, "gtk-theme-name", &theme, nullptr);
  if (theme != nullptr && g_str_has_suffix(theme, "-dark")) {
    g_autofree gchar* light =
        g_strndup(theme, strlen(theme) - strlen("-dark"));
    g_object_set(settings, "gtk-theme-name", light, nullptr);
  }
  g_object_set(settings, "gtk-application-prefer-dark-theme",
               g_variant_get_uint32(value) == 1, nullptr);
}

static void color_scheme_changed_cb(GDBusConnection* connection,
                                    const gchar* sender,
                                    const gchar* path,
                                    const gchar* interface,
                                    const gchar* signal,
                                    GVariant* parameters,
                                    gpointer user_data) {
  const gchar* name_space = nullptr;
  const gchar* key = nullptr;
  g_autoptr(GVariant) value = nullptr;
  g_variant_get(parameters, "(&s&sv)", &name_space, &key, &value);
  if (g_strcmp0(name_space, "org.freedesktop.appearance") == 0 &&
      g_strcmp0(key, "color-scheme") == 0) {
    apply_color_scheme(value);
  }
}

static void follow_color_scheme() {
  GDBusConnection* bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
      "org.freedesktop.portal.Settings", "ReadOne",
      g_variant_new("(ss)", "org.freedesktop.appearance", "color-scheme"),
      G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE, 1000, nullptr, nullptr);
  if (reply != nullptr) {
    g_autoptr(GVariant) value = nullptr;
    g_variant_get(reply, "(v)", &value);
    apply_color_scheme(value);
  }
  g_dbus_connection_signal_subscribe(
      bus, "org.freedesktop.portal.Desktop", "org.freedesktop.portal.Settings",
      "SettingChanged", "/org/freedesktop/portal/desktop", nullptr,
      G_DBUS_SIGNAL_FLAGS_NONE, color_scheme_changed_cb, nullptr, nullptr);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void queue_resize_leaves(GtkWidget* widget, gpointer) {
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), queue_resize_leaves, nullptr);
  } else {
    gtk_widget_queue_resize(widget);
  }
}

// On Wayland, hiding the window destroys its surface and Flutter's subsurface
// with it. Flutter attaches a new subsurface when its widget is allocated, but
// a window shown again at the same size is not reallocated, so it stays blank.
static gboolean window_map_cb(GtkWidget* window, GdkEvent* event,
                              FlView* view) {
  queue_resize_leaves(GTK_WIDGET(view), nullptr);
  return FALSE;
}

// Implements GApplication::activate: opens the window, or brings the open
// one to the front when Blick is started again.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window != nullptr) {
    gtk_widget_show(GTK_WIDGET(self->window));
    gtk_window_present(self->window);
    return;
  }

  follow_color_scheme();
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  gtk_window_set_default_size(window, 1100, 760);
  gtk_window_set_title(window, "Blick");
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  g_autofree gchar* dir = exe != nullptr ? g_path_get_dirname(exe) : nullptr;
  g_autofree gchar* icon =
      dir != nullptr
          ? g_build_filename(dir, "data", "com.excelano.blick.png", nullptr)
          : nullptr;
  if (icon == nullptr ||
      !gtk_window_set_icon_from_file(window, icon, nullptr)) {
    gtk_window_set_icon_name(window, "com.excelano.blick");
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#06142A");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  g_signal_connect(window, "map-event", G_CALLBACK(window_map_cb), view);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);

  // One Blick per session, so starting it again shows the running window.
  // BLICK_NON_UNIQUE runs a separate copy beside one already open.
  GApplicationFlags flags = G_APPLICATION_DEFAULT_FLAGS;
  if (g_getenv("BLICK_NON_UNIQUE") != nullptr) {
    flags = G_APPLICATION_NON_UNIQUE;
  }
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     flags, nullptr));
}
