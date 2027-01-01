#pragma once
#include <atomic>
#include <cstdint>
#include <deque>
#include <map>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "config.h"
#include "server.h"
#include "state.h"

class AudioBridge {
public:
    AudioBridge(const BridgeConfig& cfg, RadioState& state, Server& server);
    ~AudioBridge();

    void start();
    void shutdown();
    void set_config(const BridgeConfig& cfg);

    // Thread-safe: called from TciBridge::on_binary with interleaved stereo float32 samples.
    void push_tx_audio(std::vector<float>&& stereo);

    // Called from TciBridge on the server thread to track audio subscribers & TX owner.
    void add_audio_client(ClientId id);
    void remove_audio_client(ClientId id);
    void set_tx_owner(ClientId id);  // 0 = none

    // A client's own stream format (audio_stream_channels, audio_stream_samples). One that asked for one
    // channel gets its receive audio and its transmit requests in one channel and in blocks of its own size;
    // every other client gets the two channels and the 50 ms blocks the bridge has always sent.
    void set_client_channels(ClientId id, int channels);  // 1 or 2
    int client_channels(ClientId id);
    void set_client_samples(ClientId id, int samples);
    void forget_client(ClientId id);

private:
    void worker_main();
    void emit_rx_and_chrono(const float* stereo_interleaved, size_t frames, int sample_rate);
    size_t pop_tx_samples(float* dst_interleaved, size_t frames);

    BridgeConfig cfg_;
    RadioState& state_;
    Server& server_;

    std::mutex mu_;
    std::string active_device_;
    bool restart_req_ = false;
    std::atomic<bool> quit_{false};
    std::thread worker_;

    std::mutex tx_mu_;
    std::deque<float> tx_fifo_;  // interleaved stereo samples, capped at ~1.6s

    std::mutex clients_mu_;
    std::vector<ClientId> audio_clients_;
    ClientId tx_owner_ = 0;

    struct ClientStream {
        int channels = 2;
        int samples = 0;             // its audio_stream_samples; 0 = it never said
        std::vector<float> pending;  // one channel: receive audio short of a block
        size_t owed = 0;             // one channel: transmit samples not yet asked for
        bool keyed = false;
        uint32_t rx_cnt = 0;
        uint32_t tx_cnt = 0;
    };
    std::map<ClientId, ClientStream> streams_;  // guarded by clients_mu_

    uint32_t rx_cnt_ = 0;
    uint32_t tx_cnt_ = 0;
};
