#pragma once

#if defined(__APPLE__) || defined(_WIN32)
void WaveOverlay_OnAudioBlockDouble(const double* const* chPtrs, int nch, int len, double srate, int playState);
void WaveOverlay_Tick(int playState, double playPos, bool enabled);
void WaveOverlay_Shutdown();
#else
inline void WaveOverlay_OnAudioBlockDouble(const double* const*, int, int, double, int) {}
inline void WaveOverlay_Tick(int, double, bool) {}
inline void WaveOverlay_Shutdown() {}
#endif
