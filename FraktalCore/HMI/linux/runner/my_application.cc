#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // 'fraktal/panel' (lib/data/panel_platform_io.dart): quit, fullscreen and
  // the idle inhibitor of an unattended panel (H46).
  FlMethodChannel* panel_channel;
  GtkWindow* window;
  gboolean fullscreen;
  guint inhibit_cookie;
  // A setFullscreen answered once the window manager applied it, or when
  // the wait times out with whatever state the window then has.
  FlMethodCall* pending_fullscreen;
  guint pending_timeout;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Answers a waiting setFullscreen. Only while the engine is alive: after the
// window (and with it the FlView and its engine) is destroyed there is no one
// to answer, so the call is just released.
static void panel_answer_fullscreen(MyApplication* self) {
  if (self->pending_timeout != 0) {
    g_source_remove(self->pending_timeout);
    self->pending_timeout = 0;
  }
  if (self->pending_fullscreen == nullptr) return;
  if (self->window == nullptr) {
    g_clear_object(&self->pending_fullscreen);
    return;
  }
  g_autoptr(FlValue) reached = fl_value_new_bool(self->fullscreen);
  g_autoptr(FlMethodResponse) response =
      FL_METHOD_RESPONSE(fl_method_success_response_new(reached));
  fl_method_call_respond(self->pending_fullscreen, response, nullptr);
  g_clear_object(&self->pending_fullscreen);
}

static gboolean panel_fullscreen_timeout(gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->pending_timeout = 0;
  panel_answer_fullscreen(self);
  return G_SOURCE_REMOVE;
}

static gboolean panel_window_state_cb(GtkWidget* widget,
                                      GdkEventWindowState* event,
                                      gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  if (event->changed_mask & GDK_WINDOW_STATE_FULLSCREEN) {
    self->fullscreen =
        (event->new_window_state & GDK_WINDOW_STATE_FULLSCREEN) != 0;
    panel_answer_fullscreen(self);
  }
  return FALSE;
}

// The window is going away, and the FlView and engine with it: answer what
// is still waiting while the channel can deliver it, release the inhibitor,
// and forget every pointer into the window so nothing later touches it.
static void panel_window_destroy_cb(GtkWidget* widget, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  panel_answer_fullscreen(self);
  if (self->inhibit_cookie != 0) {
    gtk_application_uninhibit(GTK_APPLICATION(self), self->inhibit_cookie);
    self->inhibit_cookie = 0;
  }
  if (self->panel_channel != nullptr) {
    fl_method_channel_set_method_call_handler(self->panel_channel, nullptr,
                                              nullptr, nullptr);
  }
  g_clear_object(&self->panel_channel);
  self->window = nullptr;
}

static void panel_set_keep_awake(MyApplication* self, gboolean enable) {
  if (enable && self->inhibit_cookie == 0 && self->window != nullptr) {
    self->inhibit_cookie = gtk_application_inhibit(
        GTK_APPLICATION(self), self->window,
        static_cast<GtkApplicationInhibitFlags>(GTK_APPLICATION_INHIBIT_IDLE |
                                                GTK_APPLICATION_INHIBIT_SUSPEND),
        "Fraktal operator panel");
  } else if (!enable && self->inhibit_cookie != 0) {
    gtk_application_uninhibit(GTK_APPLICATION(self), self->inhibit_cookie);
    self->inhibit_cookie = 0;
  }
}

static gboolean panel_bool_arg(FlMethodCall* call) {
  FlValue* args = fl_method_call_get_args(call);
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP)
    return FALSE;
  FlValue* value = fl_value_lookup_string(args, "value");
  return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_BOOL &&
         fl_value_get_bool(value);
}

static void panel_method_call_cb(FlMethodChannel* channel,
                                 FlMethodCall* call,
                                 gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  const gchar* method = fl_method_call_get_name(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (g_strcmp0(method, "closeApp") == 0) {
    // An orderly GTK quit: the engine and the Dart isolates shut down, so
    // native sessions are closed instead of cut off by exit(0).
    panel_set_keep_awake(self, FALSE);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    fl_method_call_respond(call, response, nullptr);
    g_application_quit(G_APPLICATION(self));
    return;
  } else if (g_strcmp0(method, "isFullscreen") == 0) {
    g_autoptr(FlValue) state = fl_value_new_bool(self->fullscreen);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(state));
  } else if (g_strcmp0(method, "setFullscreen") == 0) {
    const gboolean wanted = panel_bool_arg(call);
    // Already there only when nothing is in flight: a true-then-false
    // toggle sends the false while the true is still pending, and the
    // window must still be asked to leave fullscreen.
    if (self->window == nullptr ||
        (self->pending_fullscreen == nullptr && wanted == self->fullscreen)) {
      g_autoptr(FlValue) state = fl_value_new_bool(self->fullscreen);
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(state));
    } else {
      // A newer request supersedes one still waiting.
      panel_answer_fullscreen(self);
      self->pending_fullscreen = FL_METHOD_CALL(g_object_ref(call));
      self->pending_timeout =
          g_timeout_add(1000, panel_fullscreen_timeout, self);
      if (wanted) {
        gtk_window_fullscreen(self->window);
      } else {
        gtk_window_unfullscreen(self->window);
      }
      return;
    }
  } else if (g_strcmp0(method, "setKeepAwake") == 0) {
    panel_set_keep_awake(self, panel_bool_arg(call));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "fraktal_hmi");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "fraktal_hmi");
  }

  gtk_window_set_default_size(window, 1280, 720);

  // The Fraktal icon, installed beside the bundle's other data
  // (tool/brand/brand_assets_test.dart renders it). A missing file leaves
  // the desktop's default icon; it is never an error.
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe != nullptr) {
    g_autofree gchar* dir = g_path_get_dirname(exe);
    g_autofree gchar* icon =
        g_build_filename(dir, "data", "app_icon.png", nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  self->window = window;
  g_signal_connect(window, "window-state-event",
                   G_CALLBACK(panel_window_state_cb), self);
  // Connected before the view's own teardown runs: GtkWidget::destroy runs
  // user handlers before the class handler destroys the children.
  g_signal_connect(window, "destroy", G_CALLBACK(panel_window_destroy_cb),
                   self);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->panel_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "fraktal/panel", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->panel_channel, panel_method_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  // Release the idle inhibitor and answer a fullscreen request still
  // waiting, before the engine the channel belongs to goes away.
  panel_set_keep_awake(self, FALSE);
  panel_answer_fullscreen(self);

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  // A timeout still armed holds a raw pointer to this object.
  if (self->pending_timeout != 0) {
    g_source_remove(self->pending_timeout);
    self->pending_timeout = 0;
  }
  g_clear_object(&self->pending_fullscreen);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->panel_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
