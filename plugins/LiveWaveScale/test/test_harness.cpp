#include <cassert>
#include <cstdio>
#include <cstring>
#include <dlfcn.h>

#include "reaper_plugin.h"
#include "../src/wave_overlay.h"

static int g_nextCmd = 50000;
static int g_cmdToggle = 0;
static bool (*g_onCommand)(int, int) = nullptr;
static int (*g_toggleCb)(int) = nullptr;

static int mockAudio_RegHardwareHook(bool, void*) { return 1; }
static int mockGetPlayState() { return 0; }
static int mockCountTracks(void*) { return 0; }
static void* mockGetTrack(void*, int) { return nullptr; }
static double mockGetMediaTrackInfo_Value(void*, const char*) { return 0.0; }
static int mockGetNumAudioInputs() { return 2; }
static int mockCountTrackMediaItems(void*) { return 0; }
static void* mockGetTrackMediaItem(void*, int) { return nullptr; }
static void* mockGetTake(void*, int) { return nullptr; }
static double mockGetMediaItemInfo_Value(void*, const char*) { return 0.0; }
static void mockRefreshToolbar2(int, int) {}
static void mockSetExtState(const char*, const char*, const char*, bool) {}
static const char* mockGetExtState(const char*, const char*) { return ""; }
static double mockGetPlayPosition() { return 0.0; }
static double mockGetCursorPosition() { return 0.0; }
static double mockGetOutputLatency() { return 0.01; }
static void* mockGetMainHwnd() { return nullptr; }
static void mockGetSet_ArrangeView2(void*, bool, int, int, double* s, double* e) {
  if (s) *s = 0.0;
  if (e) *e = 10.0;
}
static void* mockget_config_var(const char*, int* sz) {
  if (sz) *sz = 0;
  return nullptr;
}
static int mockprojectconfig_var_getoffs(const char*, int* sz) {
  if (sz) *sz = 0;
  return -1;
}
static void* mockprojectconfig_var_addr(void*, int) { return nullptr; }
static void* mockCreateTakeAudioAccessor(void*) { return nullptr; }
static void mockDestroyAudioAccessor(void*) {}
static int mockGetAudioAccessorSamples(void*, int, int, double, int, double*) { return 0; }

static int mockRegister(const char* name, void* info) {
  if (strcmp(name, "custom_action") == 0) {
    auto* a = (custom_action_register_t*)info;
    int id = g_nextCmd++;
    if (strcmp(a->idStr, "LIVEWAVESCALE_TOGGLE") == 0) g_cmdToggle = id;
    return id;
  }
  if (strcmp(name, "hookcommand") == 0) g_onCommand = (bool (*)(int, int))info;
  if (strcmp(name, "toggleaction") == 0) g_toggleCb = (int (*)(int))info;
  return 1;
}

static void* mockGetFunc(const char* name) {
  if (strcmp(name, "Audio_RegHardwareHook") == 0) return (void*)mockAudio_RegHardwareHook;
  if (strcmp(name, "GetPlayState") == 0) return (void*)mockGetPlayState;
  if (strcmp(name, "CountTracks") == 0) return (void*)mockCountTracks;
  if (strcmp(name, "GetTrack") == 0) return (void*)mockGetTrack;
  if (strcmp(name, "GetMediaTrackInfo_Value") == 0) return (void*)mockGetMediaTrackInfo_Value;
  if (strcmp(name, "GetNumAudioInputs") == 0) return (void*)mockGetNumAudioInputs;
  if (strcmp(name, "CountTrackMediaItems") == 0) return (void*)mockCountTrackMediaItems;
  if (strcmp(name, "GetTrackMediaItem") == 0) return (void*)mockGetTrackMediaItem;
  if (strcmp(name, "GetTake") == 0) return (void*)mockGetTake;
  if (strcmp(name, "GetMediaItemInfo_Value") == 0) return (void*)mockGetMediaItemInfo_Value;
  if (strcmp(name, "RefreshToolbar2") == 0) return (void*)mockRefreshToolbar2;
  if (strcmp(name, "SetExtState") == 0) return (void*)mockSetExtState;
  if (strcmp(name, "GetExtState") == 0) return (void*)mockGetExtState;
  if (strcmp(name, "GetPlayPosition") == 0) return (void*)mockGetPlayPosition;
  if (strcmp(name, "GetCursorPosition") == 0) return (void*)mockGetCursorPosition;
  if (strcmp(name, "GetOutputLatency") == 0) return (void*)mockGetOutputLatency;
  if (strcmp(name, "GetMainHwnd") == 0) return (void*)mockGetMainHwnd;
  if (strcmp(name, "GetSet_ArrangeView2") == 0) return (void*)mockGetSet_ArrangeView2;
  if (strcmp(name, "get_config_var") == 0) return (void*)mockget_config_var;
  if (strcmp(name, "projectconfig_var_getoffs") == 0) return (void*)mockprojectconfig_var_getoffs;
  if (strcmp(name, "projectconfig_var_addr") == 0) return (void*)mockprojectconfig_var_addr;
  if (strcmp(name, "CreateTakeAudioAccessor") == 0) return (void*)mockCreateTakeAudioAccessor;
  if (strcmp(name, "DestroyAudioAccessor") == 0) return (void*)mockDestroyAudioAccessor;
  if (strcmp(name, "GetAudioAccessorSamples") == 0) return (void*)mockGetAudioAccessorSamples;
  return nullptr;
}

int main() {
  assert(WaveOverlay_ResolveRecordStart(100.10, 100.0) == 100.0);
  assert(WaveOverlay_ResolveRecordStart(100.10, 10.0) == 100.10);
  assert(WaveOverlay_ResolveRecordStart(-1.0, 25.0) == 25.0);
  assert(WaveOverlay_ResolveRecordStart(-1.0, -1.0) == 0.0);

  void* h = dlopen("../macos/reaper_livewavescale.dylib", RTLD_NOW);
  assert(h != nullptr);
  auto entry = (int (*)(REAPER_PLUGIN_HINSTANCE, reaper_plugin_info_t*))dlsym(h, "ReaperPluginEntry");
  assert(entry != nullptr);

  reaper_plugin_info_t rec{};
  rec.caller_version = REAPER_PLUGIN_VERSION;
  rec.GetFunc = mockGetFunc;
  rec.Register = mockRegister;
  int ok = entry(nullptr, &rec);
  assert(ok == 1);
  assert(g_cmdToggle != 0);
  assert(g_toggleCb(g_cmdToggle) == 1);
  assert(g_onCommand(g_cmdToggle, 0) == true);
  assert(g_toggleCb(g_cmdToggle) == 0);

  entry(nullptr, nullptr);
  dlclose(h);
  printf("LiveWaveScale Test (record start + dlopen + ReaperPluginEntry + Toggle): PASSED\n");
  return 0;
}
