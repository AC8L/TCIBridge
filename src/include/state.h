#pragma once
#include <cstdint>
#include <string>

// Same fields and defaults as the Python RadioState.
struct RadioState {
    int64_t vfo_a = 14074000;
    int64_t vfo_b = 14074000;
    std::string mode = "digu";
    bool tx = false;
    bool tune = false;
    int drive = 50;
    int sample_rate = 48000;
    bool audio_enabled = false;
    int audio_channels = 2;
    std::string audio_sample_type = "float32";
    int audio_samples = 2048;
    bool split = false;
    bool rx_filter_known = false;   // the radio's receive filter was read (Lab599 TX-500MP only)
    int rx_filter_low = 0;          // what it passes, in Hz of audio
    int rx_filter_high = 0;
};
