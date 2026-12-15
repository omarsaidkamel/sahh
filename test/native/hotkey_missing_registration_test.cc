#include <cassert>

// Include the implementation to exercise its private method handlers without
// changing the plugin's public API or adding a native test framework.
#include "../../sahh/packages/hotkey_manager_linux/linux/hotkey_manager_linux_plugin.cc"

int main() {
  // uni_platform selects GTK's first symbol for logical Space, KP_Space.
  // The application uses physical Space and must bind the regular key.
  assert(std::string(gdk_keyval_name(normalize_key_code(GDK_KEY_KP_Space))) ==
         "space");
  assert(normalize_key_code(GDK_KEY_s) == GDK_KEY_s);
  hotkey_id_map.clear();
  // A stale callback must be ignored before accessing the event channel.
  handle_key_down("<Control>space", nullptr);
  assert(hotkey_id_map.empty());

  g_autoptr(FlValue) arguments = fl_value_new_map();
  fl_value_set_string_take(arguments, "identifier",
                           fl_value_new_string("already-removed"));
  for (int attempt = 0; attempt < 2; ++attempt) {
    g_autoptr(FlMethodResponse) response = hkm_unregister(nullptr, arguments);
    assert(FL_IS_METHOD_SUCCESS_RESPONSE(response));
    FlValue* result = fl_method_success_response_get_result(
        FL_METHOD_SUCCESS_RESPONSE(response));
    assert(fl_value_get_bool(result));
    assert(hotkey_id_map.empty());
  }
  return 0;
}
