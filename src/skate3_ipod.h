#pragma once

#include <atomic>
#include <cstdint>
#include <filesystem>
#include <functional>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>

#include <SDL3/SDL.h>
#include <rex/ui/imgui_dialog.h>

namespace skate3 {

// A local music-player overlay. It does not access or modify game files.
class IpodDialog final : public rex::ui::ImGuiDialog {
 public:
  struct Track {
    std::filesystem::path path;
    std::string title;
  };

  struct DecodedTrack {
    SDL_AudioSpec spec{};
    std::vector<uint8_t> pcm;
    std::string error;
  };

  explicit IpodDialog(rex::ui::ImGuiDrawer* drawer,
                      std::function<void(bool)> visibility_changed = {});
  ~IpodDialog() override;

  void Show();
  void Hide();
  void Toggle();
  bool visible() const { return visible_; }

 protected:
  void OnDraw(ImGuiIO& io) override;

 private:
  void ScanLibrary();
  void BeginTrack(size_t index);
  void PollDecoder();
  void StartPlayback(DecodedTrack decoded, size_t index);
  void StopPlayback();
  void TogglePlayback();
  void PlayNext(int direction);
  void CancelDecoder();

  bool visible_ = false;
  std::function<void(bool)> visibility_changed_;
  char music_root_[2048]{};
  std::vector<Track> tracks_;
  size_t selected_index_ = 0;
  size_t playing_index_ = static_cast<size_t>(-1);
  SDL_AudioStream* stream_ = nullptr;
  bool paused_ = false;
  float gain_ = 0.8f;
  std::string status_ = "Choose a music folder and scan it.";

  std::thread decoder_thread_;
  std::atomic<bool> cancel_decode_{false};
  std::atomic<bool> decode_ready_{false};
  std::mutex decode_mutex_;
  std::optional<DecodedTrack> decode_result_;
  size_t decode_track_index_ = static_cast<size_t>(-1);
};

}  // namespace skate3
