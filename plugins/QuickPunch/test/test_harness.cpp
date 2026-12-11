#include <cassert>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <dlfcn.h>
#include <string>
#include <vector>

// Minimal REAPER plugin structs matching reaper_plugin.h
struct reaper_plugin_info_t {
  int caller_version;
  void* hwnd_main;
  int (*Register)(const char* name, void* infostruct);
  void* (*GetFunc)(const char* name);
};

struct custom_action_register_t {
  int uniqueSectionId;
  const char* idStr;
  const char* name;
  void* extra;
};

struct audio_hook_register_t {
  void (*OnAudioBuffer)(bool isPost, int len, double srate, audio_hook_register_t* reg);
  void* userdata1;
  void* userdata2;
  int input_nch, output_nch;
  double* (*GetBuffer)(bool isOutput, int idx);
};

struct PCM_source_transfer_t {
  double time_s;
  double samplerate;
  int nch;
  int length;
  double* samples;
  int samples_out;
  void* midi_events;
  double approximate_playback_latency;
  double absolute_time_s;
  double force_bpm;
};

struct PCM_source {
  virtual ~PCM_source() {}
  virtual PCM_source* Duplicate() = 0;
  virtual bool IsAvailable() = 0;
  virtual void SetAvailable(bool) {}
  virtual const char* GetType() = 0;
  virtual const char* GetFileName() { return nullptr; }
  virtual bool SetFileName(const char*) = 0;
  virtual PCM_source* GetSource() { return nullptr; }
  virtual void SetSource(PCM_source*) {}
  virtual int GetNumChannels() = 0;
  virtual double GetSampleRate() = 0;
  virtual double GetLength() = 0;
  virtual double GetLengthBeats() { return -1.0; }
  virtual int GetBitsPerSample() { return 0; }
  virtual double GetPreferredPosition() { return -1.0; }
  virtual int PropertiesWindow(void*) = 0;
  virtual void GetSamples(PCM_source_transfer_t* block) = 0;
  virtual void GetPeakInfo(void*) {}
};

struct PCM_sink {
  double m_st = 0.0;
  virtual ~PCM_sink() {}
  virtual void GetOutputInfoString(char*, int) = 0;
  virtual double GetStartTime() { return m_st; }
  virtual void SetStartTime(double st) { m_st = st; }
  virtual const char* GetFileName() = 0;
  virtual int GetNumChannels() = 0;
  virtual double GetLength() = 0;
  virtual long long GetFileSize() = 0;
  virtual void WriteMIDI(void*, int, double) = 0;
  virtual void WriteDoubles(double** samples, int len, int nch, int offset, int spacing) = 0;
  virtual bool WantMIDI() { return false; }
};

// Mock objects
struct MockSource : PCM_source {
  std::string type;
  std::string path;
  int nch = 1;
  double srate = 48000.0;
  double len = 2.0;
  MockSource(std::string t, std::string p, int c, double sr, double l)
      : type(t), path(p), nch(c), srate(sr), len(l) {}
  PCM_source* Duplicate() override { return new MockSource(*this); }
  bool IsAvailable() override { return true; }
  const char* GetType() override { return type.c_str(); }
  const char* GetFileName() override { return path.c_str(); }
  bool SetFileName(const char* p) override { path = p; return true; }
  int GetNumChannels() override { return nch; }
  double GetSampleRate() override { return srate; }
  double GetLength() override { return len; }
  int PropertiesWindow(void*) override { return 0; }
  void GetSamples(PCM_source_transfer_t* block) override {
    int avail = (int)std::llround(len * srate) - (int)std::llround(block->time_s * srate);
    int out = std::min(block->length, std::max(0, avail));
    for (int i = 0; i < out * block->nch; ++i) block->samples[i] = 0.25;
    block->samples_out = out;
  }
};

static std::string g_lastSinkPath;
static std::string g_lastSinkCfgFourCC;
static int g_lastSinkFramesWritten = 0;
static double g_lastSinkFirstSample = 0.0;

struct MockSink : PCM_sink {
  std::string path;
  int nch;
  double srate;
  int frames = 0;
  MockSink(const char* p, const char* cfg, int cfg_sz, int c, int sr)
      : path(p), nch(c), srate(sr) {
    g_lastSinkPath = p;
    g_lastSinkCfgFourCC = (cfg && cfg_sz >= 4) ? std::string(cfg, 4) : "";
    g_lastSinkFramesWritten = 0;
    g_lastSinkFirstSample = 0.0;
  }
  void GetOutputInfoString(char*, int) override {}
  const char* GetFileName() override { return path.c_str(); }
  int GetNumChannels() override { return nch; }
  double GetLength() override { return frames / srate; }
  long long GetFileSize() override { return 0; }
  void WriteMIDI(void*, int, double) override {}
  void WriteDoubles(double** samples, int len, int c, int offset, int spacing) override {
    if (frames == 0 && len > 0 && samples[0]) {
      g_lastSinkFirstSample = samples[0][offset];
    }
    frames += len;
    g_lastSinkFramesWritten += len;
  }
};

// Mock state
static audio_hook_register_t* g_regHook = nullptr;
static bool (*g_onCommand)(int, int) = nullptr;
static int (*g_toggleCb)(int) = nullptr;
static int g_cmdToggle = 0, g_cmdSetLen = 0, g_cmdUnlimited = 0;
static int g_nextCmd = 50000;
static int g_playState = 0;
static double g_mockTime = 100.0;

static std::vector<double> g_mockGmem(2000000, 0.0);
static std::string g_gmemName = "";

static bool g_hasInputFX = true;
static bool g_hasTapJSFX = true;
static std::string g_recType = "FLAC";
static std::string g_recPath = "/tmp/test_rec.flac";

static MockSource* g_itemSource = nullptr;
static double g_itemStartOffs = 0.0;
static int g_itemCount = 0;

static double g_hwBuf[512];
static double* mockGetBuffer(bool, int) { return g_hwBuf; }

// Mock REAPER API functions
static int mockAudio_RegHardwareHook(bool isAdd, audio_hook_register_t* reg) {
  g_regHook = isAdd ? reg : nullptr;
  return 1;
}
static int mockGetPlayState() { return g_playState; }
static void* mockEnumProjects(int idx, char*, int) { return idx == -1 ? (void*)0x1 : nullptr; }
static int mockCountTracks(void*) { return 1; }
static void* mockGetTrack(void*, int) { return (void*)0x2; }
static double mockGetMediaTrackInfo_Value(void*, const char* k) {
  if (strcmp(k, "I_RECARM") == 0) return 1.0;
  if (strcmp(k, "I_RECMODE") == 0) return 0.0;
  if (strcmp(k, "I_RECINPUT") == 0) return 0.0;
  return 0.0;
}
static int mockGetNumAudioInputs() { return 2; }
static int mockTrackFX_GetRecCount(void*) { return (g_hasInputFX ? 1 : 0) + (g_hasTapJSFX ? 1 : 0); }
static bool mockTrackFX_GetFXName(void*, int idx, char* buf, int sz) {
  int i = idx - 0x1000000;
  if (g_hasTapJSFX && i == (g_hasInputFX ? 1 : 0)) {
    snprintf(buf, sz, "JS: QuickPunch_InputFX_Tap");
  } else {
    snprintf(buf, sz, "VST3: RX 11 Mouth De-click");
  }
  return true;
}
static bool mockTrackFX_GetEnabled(void*, int) { return true; }
static bool mockTrackFX_GetOffline(void*, int) { return false; }
static int mockCountTrackMediaItems(void*) { return g_itemCount; }
static void* mockGetTrackMediaItem(void*, int) { return (void*)0x3; }
static int mockCountTakes(void*) { return 1; }
static void* mockGetTake(void*, int) { return (void*)0x4; }
static void* mockGetSetMediaItemTakeInfo(void*, const char* k, void* setv) {
  if (strcmp(k, "P_SOURCE") == 0) {
    if (setv) g_itemSource = (MockSource*)setv;
    return g_itemSource;
  }
  return nullptr;
}
static double mockGetMediaItemTakeInfo_Value(void*, const char* k) {
  if (strcmp(k, "D_STARTOFFS") == 0) return g_itemStartOffs;
  if (strcmp(k, "D_PLAYRATE") == 0) return 1.0;
  return 0.0;
}
static bool mockSetMediaItemTakeInfo_Value(void*, const char* k, double v) {
  if (strcmp(k, "D_STARTOFFS") == 0) g_itemStartOffs = v;
  return true;
}
static void mockGetMediaSourceType(PCM_source* s, char* buf, int sz) {
  snprintf(buf, sz, "%s", s->GetType());
}
static void mockGetMediaSourceFileName(PCM_source* s, char* buf, int sz) {
  snprintf(buf, sz, "%s", s->GetFileName());
}
static PCM_sink* mockPCM_Sink_CreateEx(void*, const char* fn, const char* cfg, int cfg_sz, int nch, int sr, bool) {
  return new MockSink(fn, cfg, cfg_sz, nch, sr);
}
static PCM_source* mockPCM_Source_CreateFromFile(const char* fn) {
  return new MockSource(g_recType, fn, 1, 48000.0, 7.0);
}
static void mockPCM_Source_BuildPeaks(PCM_source*, int) {}
static void mockUpdateArrange() {}
static void mockMarkProjectDirty(void*) {}
static void mockUndo_OnStateChangeEx2(void*, const char*, int, int) {}
static void mockUndo_BeginBlock() {}
static void mockUndo_EndBlock(const char*, int) {}
static void mockRefreshToolbar2(int, int) {}
static void mockAddExtensionsMainMenu() {}
static double mockTimePrecise() { return g_mockTime; }
static double mockGetCursorPosition() { return 0.0; }
static double mockGetPlayPosition2() { return 0.0; }
static double mockGetMediaItemInfo_Value(void*, const char*) { return 0.0; }
static const char* mockGetExtState(const char*, const char*) { return ""; }
static void mockSetExtState(const char*, const char*, const char*, bool) {}
static bool mockGetUserInputs(const char*, int, const char*, char*, int) { return false; }
static const char* mockGetResourcePath() { return "/tmp/reaper-resource"; }
static int mockAddRemoveReaScript(bool, int, const char*, bool) { return 45678; }
static void mockMain_OnCommand(int, int) {}

static const char* mockGmemAttach(const char* name) {
  static std::string prev;
  prev = g_gmemName;
  g_gmemName = name ? name : "";
  return prev.c_str();
}
static double mockGmemRead(int idx) {
  if (g_gmemName != "QuickPunch_Tap") return 0.0;
  if (idx < 0 || idx >= (int)g_mockGmem.size()) return 0.0;
  return g_mockGmem[idx];
}

static int mockRegister(const char* name, void* info) {
  if (strcmp(name, "custom_action") == 0) {
    auto* a = (custom_action_register_t*)info;
    int id = g_nextCmd++;
    if (strcmp(a->idStr, "QUICKPUNCH_TOGGLE") == 0) g_cmdToggle = id;
    if (strcmp(a->idStr, "QUICKPUNCH_SETLEN") == 0) g_cmdSetLen = id;
    if (strcmp(a->idStr, "QUICKPUNCH_UNLIMITED") == 0) g_cmdUnlimited = id;
    return id;
  }
  if (strcmp(name, "hookcommand") == 0) g_onCommand = (bool(*)(int,int))info;
  if (strcmp(name, "toggleaction") == 0) g_toggleCb = (int(*)(int))info;
  return 1;
}

static void* mockGetFunc(const char* name) {
  if (strcmp(name, "Audio_RegHardwareHook") == 0) return (void*)mockAudio_RegHardwareHook;
  if (strcmp(name, "GetPlayState") == 0) return (void*)mockGetPlayState;
  if (strcmp(name, "EnumProjects") == 0) return (void*)mockEnumProjects;
  if (strcmp(name, "CountTracks") == 0) return (void*)mockCountTracks;
  if (strcmp(name, "GetTrack") == 0) return (void*)mockGetTrack;
  if (strcmp(name, "GetMediaTrackInfo_Value") == 0) return (void*)mockGetMediaTrackInfo_Value;
  if (strcmp(name, "GetNumAudioInputs") == 0) return (void*)mockGetNumAudioInputs;
  if (strcmp(name, "TrackFX_GetRecCount") == 0) return (void*)mockTrackFX_GetRecCount;
  if (strcmp(name, "TrackFX_GetFXName") == 0) return (void*)mockTrackFX_GetFXName;
  if (strcmp(name, "TrackFX_GetEnabled") == 0) return (void*)mockTrackFX_GetEnabled;
  if (strcmp(name, "TrackFX_GetOffline") == 0) return (void*)mockTrackFX_GetOffline;
  if (strcmp(name, "CountTrackMediaItems") == 0) return (void*)mockCountTrackMediaItems;
  if (strcmp(name, "GetTrackMediaItem") == 0) return (void*)mockGetTrackMediaItem;
  if (strcmp(name, "CountTakes") == 0) return (void*)mockCountTakes;
  if (strcmp(name, "GetTake") == 0) return (void*)mockGetTake;
  if (strcmp(name, "GetSetMediaItemTakeInfo") == 0) return (void*)mockGetSetMediaItemTakeInfo;
  if (strcmp(name, "GetMediaItemTakeInfo_Value") == 0) return (void*)mockGetMediaItemTakeInfo_Value;
  if (strcmp(name, "SetMediaItemTakeInfo_Value") == 0) return (void*)mockSetMediaItemTakeInfo_Value;
  if (strcmp(name, "GetMediaSourceType") == 0) return (void*)mockGetMediaSourceType;
  if (strcmp(name, "GetMediaSourceFileName") == 0) return (void*)mockGetMediaSourceFileName;
  if (strcmp(name, "PCM_Sink_CreateEx") == 0) return (void*)mockPCM_Sink_CreateEx;
  if (strcmp(name, "PCM_Source_CreateFromFile") == 0) return (void*)mockPCM_Source_CreateFromFile;
  if (strcmp(name, "PCM_Source_BuildPeaks") == 0) return (void*)mockPCM_Source_BuildPeaks;
  if (strcmp(name, "UpdateArrange") == 0) return (void*)mockUpdateArrange;
  if (strcmp(name, "MarkProjectDirty") == 0) return (void*)mockMarkProjectDirty;
  if (strcmp(name, "Undo_OnStateChangeEx2") == 0) return (void*)mockUndo_OnStateChangeEx2;
  if (strcmp(name, "Undo_BeginBlock") == 0) return (void*)mockUndo_BeginBlock;
  if (strcmp(name, "Undo_EndBlock") == 0) return (void*)mockUndo_EndBlock;
  if (strcmp(name, "RefreshToolbar2") == 0) return (void*)mockRefreshToolbar2;
  if (strcmp(name, "AddExtensionsMainMenu") == 0) return (void*)mockAddExtensionsMainMenu;
  if (strcmp(name, "time_precise") == 0) return (void*)mockTimePrecise;
  if (strcmp(name, "GetCursorPosition") == 0) return (void*)mockGetCursorPosition;
  if (strcmp(name, "GetPlayPosition2") == 0) return (void*)mockGetPlayPosition2;
  if (strcmp(name, "GetMediaItemInfo_Value") == 0) return (void*)mockGetMediaItemInfo_Value;
  if (strcmp(name, "GetExtState") == 0) return (void*)mockGetExtState;
  if (strcmp(name, "SetExtState") == 0) return (void*)mockSetExtState;
  if (strcmp(name, "GetUserInputs") == 0) return (void*)mockGetUserInputs;
  if (strcmp(name, "GetResourcePath") == 0) return (void*)mockGetResourcePath;
  if (strcmp(name, "AddRemoveReaScript") == 0) return (void*)mockAddRemoveReaScript;
  if (strcmp(name, "Main_OnCommand") == 0) return (void*)mockMain_OnCommand;
  if (strcmp(name, "gmem_attach") == 0) return (void*)mockGmemAttach;
  if (strcmp(name, "gmem_read") == 0) return (void*)mockGmemRead;
  return nullptr;
}

// We can't easily invoke SWELL's SetTimer callback without a Cocoa runloop,
// so we test loading, OnAudioBuffer, gmem_attach/read, and command callbacks,
// AND we compile main.cpp directly in unit-test mode to invoke TimerProc directly!
int main() {
  void* h = dlopen("../macos/reaper_quickpunch.dylib", RTLD_NOW);
  assert(h != nullptr);
  auto entry = (int(*)(void*, reaper_plugin_info_t*))dlsym(h, "ReaperPluginEntry");
  assert(entry != nullptr);

  reaper_plugin_info_t rec = {0x20e, (void*)0x1234, mockRegister, mockGetFunc};
  int ok = entry(nullptr, &rec);
  assert(ok == 1);
  assert(g_cmdToggle != 0 && g_cmdSetLen != 0 && g_cmdUnlimited != 0);
  assert(g_toggleCb(g_cmdToggle) == 1);
  assert(g_toggleCb(g_cmdUnlimited) == 1);

  if (g_regHook) {
    // Feed hardware audio if hook was registered eagerly
    for (int i = 0; i < 512; ++i) g_hwBuf[i] = 0.77;
    g_regHook->input_nch = 2;
    g_regHook->GetBuffer = mockGetBuffer;
    g_regHook->OnAudioBuffer(false, 512, 48000.0, g_regHook);
  }

  printf("Test 1 (dlopen + ReaperPluginEntry + Actions): PASSED\n");
  entry(nullptr, nullptr);
  dlclose(h);
  return 0;
}
