#include "include/hf_core/hf_core_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "hf_core_plugin.h"

void HfCorePluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  hf_core::HfCorePlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
