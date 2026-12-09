#import <Cocoa/Cocoa.h>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>
#include <vector>

#include "reaper_plugin_functions.h"
#include "swell/swell.h"
#undef min
#undef max
#include "wave_overlay.h"

namespace {

static constexpr int kMaxCh = 32;
static constexpr int kRingCap = 16384;

struct AudioPeakBlock {
  double dt;
  float minV[kMaxCh];
  float maxV[kMaxCh];
};

static AudioPeakBlock g_peakRing[kRingCap];
static std::atomic<uint64_t> g_ringWrite{0};
static uint64_t g_ringRead = 0;

struct TimelineBin {
  double t0;
  double t1;
  float minV[kMaxCh];
  float maxV[kMaxCh];
};

struct TrackDrawInfo {
  int ch0;
  int chCount;
  double y;
  double h;
  double vol;
};

static std::vector<TimelineBin> g_bins;
static std::vector<TimelineBin> g_calibBins;
static bool g_wasRec = false;
static bool g_pendingCalib = false;
static double g_calibTriggerTime = 0.0;
static double g_recStartPos = 0.0;
static double g_curTimelinePos = 0.0;
static double g_lastOutLat = -1.0;
static double g_autoCalibOffset = 0.0;
static bool g_hasAutoCalib = false;
static int g_calibRetries = 0;
static int g_calibCh0 = 0;
static int g_calibChCount = 1;

static HWND findTrackViewHwnd(HWND parent, int depth = 0) {
  if (!parent || depth > 4) return nullptr;
  for (HWND child = GetWindow(parent, GW_CHILD); child; child = GetWindow(child, GW_HWNDNEXT)) {
    char title[128] = {};
    GetWindowText(child, title, sizeof(title));
    if (strcasecmp(title, "trackview") == 0 || GetWindowLong(child, GWL_ID) == 1000) {
      NSView* v = (__bridge NSView*)child;
      if (v && [v frame].size.width > 100 && [v frame].size.height > 100) {
        return child;
      }
    }
  }
  HWND best = nullptr;
  double bestArea = 0.0;
  for (HWND child = GetWindow(parent, GW_CHILD); child; child = GetWindow(child, GW_HWNDNEXT)) {
    char title[128] = {};
    GetWindowText(child, title, sizeof(title));
    if (title[0] == '\0') {
      NSView* v = (__bridge NSView*)child;
      if (v) {
        NSRect r = [v frame];
        if (r.origin.x > 50 && r.origin.y > 50 && r.size.width > 200 && r.size.height > 200) {
          double area = r.size.width * r.size.height;
          if (area > bestArea) {
            bestArea = area;
            best = child;
          }
        }
      }
    }
  }
  return best;
}

static double getProjectPeakGain() {
  int sz = 0;
  const char* keys[] = {"projpeaksgain", "projpeakgain", "peakgain", "projpeakviewgain", "peakviewgain"};
  if (projectconfig_var_getoffs && projectconfig_var_addr) {
    for (const char* k : keys) {
      int offs = projectconfig_var_getoffs(k, &sz);
      if (offs >= 0) {
        if (void* p = projectconfig_var_addr(nullptr, offs)) {
          if (sz == (int)sizeof(double)) {
            double g = *(double*)p;
            if (g > 0.01 && g < 10000.0) return g;
          } else if (sz == (int)sizeof(float)) {
            double g = (double)*(float*)p;
            if (g > 0.01 && g < 10000.0) return g;
          }
        }
      }
    }
  }
  if (get_config_var) {
    for (const char* k : keys) {
      if (void* p = get_config_var(k, &sz)) {
        if (sz == (int)sizeof(double)) {
          double g = *(double*)p;
          if (g > 0.01 && g < 10000.0) return g;
        } else if (sz == (int)sizeof(float)) {
          double g = (double)*(float*)p;
          if (g > 0.01 && g < 10000.0) return g;
        }
      }
    }
  }
  return 1.0;
}

} // namespace

@interface LWSWaveOverlayView : NSView
@end

@implementation LWSWaveOverlayView

- (BOOL)isFlipped {
  return YES;
}

- (NSView*)hitTest:(NSPoint)point {
  (void)point;
  return nil;
}

- (void)drawRect:(NSRect)dirtyRect {
  (void)dirtyRect;
  if (g_bins.empty() || !GetSet_ArrangeView2 || !CountTracks || !GetTrack || !GetMediaTrackInfo_Value) {
    return;
  }

  NSRect bounds = [self bounds];
  if (bounds.size.width <= 1.0 || bounds.size.height <= 1.0) return;

  double viewStart = 0.0;
  double viewEnd = 0.0;
  GetSet_ArrangeView2(nullptr, false, 0, 0, &viewStart, &viewEnd);
  double viewSpan = viewEnd - viewStart;
  if (viewSpan <= 1e-6) return;

  double pxPerSec = bounds.size.width / viewSpan;
  double peakGain = getProjectPeakGain();

  std::vector<TrackDrawInfo> tracks;
  int nt = CountTracks(nullptr);
  for (int i = 0; i < nt; ++i) {
    MediaTrack* tr = GetTrack(nullptr, i);
    if (!tr) continue;
    if (GetMediaTrackInfo_Value(tr, "I_RECARM") < 0.5) continue;
    double ty = GetMediaTrackInfo_Value(tr, "I_TCPY");
    double th = GetMediaTrackInfo_Value(tr, "I_TCPH");
    if (th <= 6.0 || ty + th < 0.0 || ty > bounds.size.height) continue;

    int recIn = (int)GetMediaTrackInfo_Value(tr, "I_RECINPUT");
    int ch0 = 0;
    int chCount = 1;
    if (recIn >= 0 && recIn < 1024) {
      ch0 = recIn;
      chCount = 1;
    } else if (recIn >= 1024 && recIn < 2048) {
      ch0 = recIn - 1024;
      chCount = 2;
    } else if (recIn >= 4096) {
      continue;
    }
    if (ch0 < 0 || ch0 >= kMaxCh) continue;
    if (ch0 + chCount > kMaxCh) chCount = kMaxCh - ch0;

    double vol = GetMediaTrackInfo_Value(tr, "D_VOL");
    if (vol <= 0.0) vol = 1.0;

    tracks.push_back(TrackDrawInfo{ch0, chCount, ty, th, vol});
  }

  if (tracks.empty()) return;

  double recT0 = g_recStartPos;
  double nativeCursorTime = g_bins.back().t1;
  if (GetPlayPosition) {
    nativeCursorTime = GetPlayPosition();
    if (GetOutputLatency) nativeCursorTime -= std::max(0.0, GetOutputLatency());
  }
  if (!std::isfinite(nativeCursorTime)) nativeCursorTime = g_bins.back().t1;

  // Do not paint over REAPER's own cursor. The peak timeline is calibrated for
  // recorded audio and can run ahead of the on-screen recording cursor, so it
  // must not define the overlay's right edge on its own.
  double cursorMargin = 2.0 / pxPerSec;
  double recT1 = std::min(g_bins.back().t1, nativeCursorTime - cursorMargin);
  recT1 = std::max(recT0, recT1);
  int xStart = (int)std::floor((recT0 - viewStart) * pxPerSec);
  int xEnd = (int)std::ceil((recT1 - viewStart) * pxPerSec);
  xStart = std::max(0, xStart);
  xEnd = std::min((int)bounds.size.width - 1, xEnd);
  if (xEnd < xStart) return;

  CGContextRef ctx = [[NSGraphicsContext currentContext] CGContext];
  CGContextSaveGState(ctx);

  for (const auto& tr : tracks) {
    CGFloat topY = (CGFloat)tr.y + 2.0;
    CGFloat laneH = (CGFloat)tr.h - 4.0;
    if (laneH < 4.0) continue;

    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, CGRectMake(xStart, topY, (CGFloat)(xEnd - xStart + 1), laneH));

    CGContextSetRGBFillColor(ctx, 0.25, 0.10, 0.22, 0.92);
    CGContextFillRect(ctx, CGRectMake(xStart, topY, (CGFloat)(xEnd - xStart + 1), laneH));

    // Aggregate peaks per physical pixel, then smooth only the loud envelope.
    // The near-zero line is drawn separately without antialiasing below.
    CGContextSetShouldAntialias(ctx, true);
    CGContextSetAllowsAntialiasing(ctx, true);

    CGFloat midY = topY + laneH * 0.5;
    CGFloat halfH = laneH * 0.48;
    CGFloat scale = std::max<CGFloat>(1.0, [[self window] backingScaleFactor]);
    CGFloat pixelW = 1.0 / scale;

    double effGain = peakGain * tr.vol;
    std::vector<CGPoint> topPts;
    std::vector<CGPoint> botPts;
    int firstPixel = (int)std::floor((CGFloat)xStart * scale);
    int endPixel = (int)std::ceil(((CGFloat)xEnd + 1.0) * scale);
    size_t pointCap = (size_t)std::max(0, endPixel - firstPixel);
    topPts.reserve(pointCap);
    botPts.reserve(pointCap);

    CGContextSetRGBFillColor(ctx, 0.94, 0.94, 0.94, 0.94);
    auto flushEnvelope = [&]() {
      if (topPts.size() == 1) {
        CGFloat y0 = std::min(topPts[0].y, botPts[0].y);
        CGFloat y1 = std::max(topPts[0].y, botPts[0].y);
        if (y1 > y0) {
          CGContextFillRect(ctx, CGRectMake(topPts[0].x, y0, pixelW, y1 - y0));
        }
      } else if (topPts.size() > 1) {
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, topPts[0].x, topPts[0].y);
        for (size_t k = 1; k < topPts.size(); ++k) {
          CGContextAddLineToPoint(ctx, topPts[k].x, topPts[k].y);
        }
        for (size_t k = botPts.size(); k-- > 0;) {
          CGContextAddLineToPoint(ctx, botPts[k].x, botPts[k].y);
        }
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
      }
      topPts.clear();
      botPts.clear();
    };

    size_t binIdx = 0;
    for (int xPixel = firstPixel; xPixel < endPixel; ++xPixel) {
      double px = xPixel / scale;
      double tPx0 = viewStart + px / pxPerSec;
      double tPx1 = viewStart + (px + pixelW) / pxPerSec;

      // Only use bins with real overlap; touching a pixel boundary is not enough.
      while (binIdx < g_bins.size() && g_bins[binIdx].t1 <= tPx0) {
        ++binIdx;
      }

      float pkMin = 0.0f;
      float pkMax = 0.0f;
      bool hasSample = false;
      size_t j = binIdx;
      while (j < g_bins.size() && g_bins[j].t0 < tPx1) {
        for (int c = 0; c < tr.chCount; ++c) {
          float mn = g_bins[j].minV[tr.ch0 + c];
          float mx = g_bins[j].maxV[tr.ch0 + c];
          if (!hasSample) {
            pkMin = mn;
            pkMax = mx;
            hasSample = true;
          } else {
            if (mn < pkMin) pkMin = mn;
            if (mx > pkMax) pkMax = mx;
          }
        }
        ++j;
      }

      // Never bridge missing audio with a diagonal line.
      if (!hasSample) {
        flushEnvelope();
        continue;
      }

      double lo = std::max(-1.0, std::min(1.0, (double)pkMin * effGain));
      double hi = std::max(-1.0, std::min(1.0, (double)pkMax * effGain));
      CGFloat yTop = midY - (CGFloat)hi * halfH;
      CGFloat yBot = midY - (CGFloat)lo * halfH;
      if (yBot - yTop < pixelW) {
        yTop = midY;
        yBot = midY;
      }

      CGFloat cx = (CGFloat)xPixel * pixelW;
      topPts.push_back(CGPointMake(cx, yTop));
      botPts.push_back(CGPointMake(cx, yBot));
    }
    flushEnvelope();

    // A solid one-pixel baseline is stable on both Retina and non-Retina displays.
    CGContextSetShouldAntialias(ctx, false);
    CGContextSetAllowsAntialiasing(ctx, false);
    CGFloat baselineY = std::lround(midY * scale) * pixelW;
    CGContextFillRect(ctx, CGRectMake(xStart, baselineY,
        (CGFloat)(xEnd - xStart + 1), pixelW));

    CGContextRestoreGState(ctx);
  }

  CGContextRestoreGState(ctx);
}

@end

static LWSWaveOverlayView* g_overlayView = nil;
static HWND g_attachedTrackView = nullptr;

static void ensureOverlayAttached() {
  if (!GetMainHwnd) return;
  HWND tv = findTrackViewHwnd(GetMainHwnd());
  if (!tv) return;

  NSView* tvView = (__bridge NSView*)tv;
  if (!tvView) return;

  if (g_overlayView && g_attachedTrackView == tv && [g_overlayView superview] == tvView) {
    return;
  }

  if (g_overlayView) {
    [g_overlayView removeFromSuperview];
    g_overlayView = nil;
  }

  NSRect bounds = [tvView bounds];
  g_overlayView = [[LWSWaveOverlayView alloc] initWithFrame:bounds];
  [g_overlayView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
  [g_overlayView setHidden:YES];
  [tvView addSubview:g_overlayView positioned:NSWindowAbove relativeTo:nil];
  g_attachedTrackView = tv;
}

void WaveOverlay_OnAudioBlockDouble(const double* const* chPtrs, int nch, int len, double srate, int playState) {
  if ((playState & 4) == 0 || !chPtrs || nch <= 0 || len <= 0 || srate < 8000.0) return;

  int useCh = std::min(nch, kMaxCh);
  constexpr int kSubBlock = 128;
  for (int start = 0; start < len; start += kSubBlock) {
    int n = std::min(kSubBlock, len - start);
    AudioPeakBlock blk{};
    blk.dt = (double)n / srate;
    for (int c = 0; c < useCh; ++c) {
      const double* p = chPtrs[c];
      if (!p) continue;
      float mn = (float)p[start];
      float mx = mn;
      for (int i = 1; i < n; ++i) {
        float v = (float)p[start + i];
        if (v < mn) mn = v;
        if (v > mx) mx = v;
      }
      blk.minV[c] = mn;
      blk.maxV[c] = mx;
    }
    uint64_t w = g_ringWrite.load(std::memory_order_relaxed);
    g_peakRing[w % kRingCap] = blk;
    g_ringWrite.store(w + 1, std::memory_order_release);
  }
}

void WaveOverlay_Tick(int playState, double playPos, bool enabled) {
  if (!enabled) {
    g_wasRec = false;
    g_pendingCalib = false;
    g_bins.clear();
    g_calibBins.clear();
    if (g_overlayView && ![g_overlayView isHidden]) {
      [g_overlayView setHidden:YES];
      [g_overlayView setNeedsDisplay:YES];
    }
    return;
  }

  bool isRec = (playState & 4) != 0;

  if (!g_wasRec && isRec) {
    ensureOverlayAttached();
    g_bins.clear();
    g_pendingCalib = false;
    g_ringRead = g_ringWrite.load(std::memory_order_acquire);
    double editPos = GetCursorPosition ? GetCursorPosition() : -1.0;
    g_recStartPos = WaveOverlay_ResolveRecordStart(playPos, editPos);
    double outLat = GetOutputLatency ? GetOutputLatency() : 0.0;
    if (g_lastOutLat < 0.0 || std::abs(outLat - g_lastOutLat) > 0.001) {
      g_lastOutLat = outLat;
      g_hasAutoCalib = false;
      g_autoCalibOffset = outLat * 2.0;
    }
    g_curTimelinePos = g_recStartPos + g_autoCalibOffset;
    if (g_overlayView) {
      [g_overlayView setHidden:NO];
    }
  } else if (g_wasRec && !isRec) {
    g_calibBins = g_bins;
    g_pendingCalib = !g_calibBins.empty();
    g_calibRetries = 0;
    g_calibTriggerTime = (double)CFAbsoluteTimeGetCurrent() + 0.18;
    g_bins.clear();
    if (g_overlayView) {
      [g_overlayView setHidden:YES];
      [g_overlayView setNeedsDisplay:YES];
    }
  }

  if (g_pendingCalib && (double)CFAbsoluteTimeGetCurrent() >= g_calibTriggerTime) {
    g_pendingCalib = false;
    if (CreateTakeAudioAccessor && GetAudioAccessorSamples && DestroyAudioAccessor &&
        CountTracks && GetTrack && CountTrackMediaItems && GetTrackMediaItem &&
        GetMediaItemInfo_Value && GetTake && !g_calibBins.empty()) {
      MediaItem* bestItem = nullptr;
      MediaTrack* bestTrack = nullptr;
      double bestDist = 1e9;
      int nt = CountTracks(nullptr);
      for (int i = 0; i < nt && !bestItem; ++i) {
        MediaTrack* tr = GetTrack(nullptr, i);
        if (!tr || GetMediaTrackInfo_Value(tr, "I_RECARM") < 0.5) continue;
        int ni = CountTrackMediaItems(tr);
        for (int j = ni - 1; j >= 0; --j) {
          MediaItem* it = GetTrackMediaItem(tr, j);
          if (!it) continue;
          double pos = GetMediaItemInfo_Value(it, "D_POSITION");
          double len = GetMediaItemInfo_Value(it, "D_LENGTH");
          double d = std::abs(pos - g_recStartPos);
          if (len >= 0.4 && d < 1.0 && d < bestDist) {
            bestDist = d;
            bestItem = it;
            bestTrack = tr;
          }
        }
      }
      if (bestItem && bestTrack) {
        int recIn = (int)GetMediaTrackInfo_Value(bestTrack, "I_RECINPUT");
        if (recIn >= 0 && recIn < 1024) { g_calibCh0 = recIn; g_calibChCount = 1; }
        else if (recIn >= 1024 && recIn < 2048) { g_calibCh0 = recIn - 1024; g_calibChCount = 2; }
        MediaItem_Take* take = GetTake(bestItem, 0);
        if (take) {
          double itemPos = GetMediaItemInfo_Value(bestItem, "D_POSITION");
          double itemLen = std::min(5.0, GetMediaItemInfo_Value(bestItem, "D_LENGTH"));
          const int sr = 48000;
          const int binSamp = 128;
          const double binDt = (double)binSamp / (double)sr;
          int numBins = (int)(itemLen / binDt);
          if (numBins > 40) {
            AudioAccessor* acc = CreateTakeAudioAccessor(take);
            if (acc) {
              std::vector<double> buf((size_t)numBins * (size_t)binSamp, 0.0);
              int ok = GetAudioAccessorSamples(acc, sr, 1, 0.0, numBins * binSamp, buf.data());
              DestroyAudioAccessor(acc);
              if (ok > 0) {
                std::vector<double> itemEnv((size_t)numBins, 0.0);
                std::vector<double> ovEnv((size_t)numBins, 0.0);
                double maxItem = 0.0;
                size_t ovIdx = 0;
                for (int b = 0; b < numBins; ++b) {
                  double pk = 0.0;
                  for (int s = 0; s < binSamp; ++s) {
                    double v = std::abs(buf[(size_t)b * binSamp + s]);
                    if (v > pk) pk = v;
                  }
                  itemEnv[b] = pk;
                  if (pk > maxItem) maxItem = pk;

                  double t0 = itemPos + b * binDt;
                  double t1 = t0 + binDt;
                  while (ovIdx < g_calibBins.size() && g_calibBins[ovIdx].t1 < t0) ++ovIdx;
                  double opk = 0.0;
                  size_t k = ovIdx;
                  while (k < g_calibBins.size() && g_calibBins[k].t0 <= t1) {
                    for (int c = 0; c < g_calibChCount && (g_calibCh0 + c) < kMaxCh; ++c) {
                      double v = std::max(std::abs((double)g_calibBins[k].minV[g_calibCh0 + c]),
                                          std::abs((double)g_calibBins[k].maxV[g_calibCh0 + c]));
                      if (v > opk) opk = v;
                    }
                    ++k;
                  }
                  ovEnv[b] = opk;
                }
                if (maxItem > 0.005) {
                  int maxLag = 150;
                  int bestLag = 0;
                  double bestCorr = -1.0;
                  for (int lag = -maxLag; lag <= maxLag; ++lag) {
                    double sX = 0, sY = 0, sXX = 0, sYY = 0, sXY = 0;
                    int cnt = 0;
                    for (int b = 0; b < numBins; ++b) {
                      int ob = b - lag;
                      if (ob < 0 || ob >= numBins) continue;
                      double x = itemEnv[b];
                      double y = ovEnv[ob];
                      sX += x; sY += y; sXX += x * x; sYY += y * y; sXY += x * y;
                      ++cnt;
                    }
                    if (cnt < 30) continue;
                    double num = cnt * sXY - sX * sY;
                    double den = std::sqrt((cnt * sXX - sX * sX) * (cnt * sYY - sY * sY));
                    double corr = (den > 1e-12) ? (num / den) : 0.0;
                    if (corr > bestCorr) {
                      bestCorr = corr;
                      bestLag = lag;
                    }
                  }
                  if (bestCorr > 0.50) {
                    g_autoCalibOffset += (double)bestLag * binDt;
                    g_hasAutoCalib = true;
                  }
                } else if (g_calibRetries < 4) {
                  ++g_calibRetries;
                  g_pendingCalib = true;
                  g_calibTriggerTime = (double)CFAbsoluteTimeGetCurrent() + 0.10;
                  return;
                }
              } else if (g_calibRetries < 4) {
                ++g_calibRetries;
                g_pendingCalib = true;
                g_calibTriggerTime = (double)CFAbsoluteTimeGetCurrent() + 0.10;
                return;
              }
            }
          }
        }
      }
    }
    g_calibBins.clear();
  }

  if (isRec) {
    uint64_t w = g_ringWrite.load(std::memory_order_acquire);
    if (w > g_ringRead && (w - g_ringRead) > (uint64_t)kRingCap) {
      g_ringRead = w - kRingCap;
    }
    while (g_ringRead < w) {
      const AudioPeakBlock& blk = g_peakRing[g_ringRead % kRingCap];
      TimelineBin bin{};
      bin.t0 = g_curTimelinePos;
      bin.t1 = g_curTimelinePos + blk.dt;
      std::memcpy(bin.minV, blk.minV, sizeof(bin.minV));
      std::memcpy(bin.maxV, blk.maxV, sizeof(bin.maxV));
      g_bins.push_back(bin);
      g_curTimelinePos = bin.t1;
      ++g_ringRead;
    }
    if (g_overlayView) {
      [g_overlayView setNeedsDisplay:YES];
    }
  }

  g_wasRec = isRec;
}

void WaveOverlay_Shutdown() {
  g_bins.clear();
  g_calibBins.clear();
  if (g_overlayView) {
    [g_overlayView removeFromSuperview];
    g_overlayView = nil;
  }
  g_attachedTrackView = nullptr;
}
