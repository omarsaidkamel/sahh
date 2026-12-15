#include "include/smart_keyboard_windows/smart_keyboard_windows_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "smart_keyboard_windows_plugin.h"

void SmartKeyboardWindowsPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  smart_keyboard_windows::SmartKeyboardWindowsPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
