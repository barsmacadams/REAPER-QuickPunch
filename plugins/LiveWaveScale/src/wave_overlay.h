#pragma once

#include <cmath>

inline double WaveOverlay_ResolveRecordStart(double playPos, double editPos) {
  // A normal record-from-stop starts exactly at the edit cursor. During
  // punch-in/playback the edit cursor may be unrelated, so use transport time.
  if (editPos >= 0.0 && playPos >= 0.0 && std::abs(playPos - editPos) < 0.25) {
    return editPos;
  }
  if (playPos >= 0.0) return playPos;
  return (editPos >= 0.0) ? editPos : 0.0;
}

#if defined(__APPLE__) || defined(_WIN32)
void WaveOverlay_OnAudioBlockDouble(const double* const* chPtrs, int nch, int len, double srate, int playState);
void WaveOverlay_Tick(int playState, double playPos, bool enabled);
void WaveOverlay_Shutdown();
#else
inline void WaveOverlay_OnAudioBlockDouble(const double* const*, int, int, double, int) {}
inline void WaveOverlay_Tick(int, double, bool) {}
inline void WaveOverlay_Shutdown() {}
#endif
