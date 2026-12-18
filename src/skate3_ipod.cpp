#include "skate3_ipod.h"

#include <algorithm>
#include <cctype>
#include <climits>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string_view>
#include <system_error>
#include <utility>

#include <imgui.h>

#include <rex/cvar.h>
#include <rex/filesystem.h>
#include <rex/logging.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <ShlObj.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#endif

REXCVAR_DEFINE_BOOL(skate3_ipod_enabled, false, "Skate 3",
                    "Enable the optional local SkatePod music overlay and its keybind.")
    .lifecycle(rex::cvar::Lifecycle::kHotReload);

namespace skate3 {
namespace {

constexpr size_t kNoTrack = static_cast<size_t>(-1);
constexpr size_t kMaxDecodedBytes = 512ull * 1024ull * 1024ull;

std::string LowerExtension(const std::filesystem::path& path) {
  std::string extension = rex::path_to_utf8(path.extension());
  std::transform(extension.begin(), extension.end(), extension.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return extension;
}

bool IsSupportedTrack(const std::filesystem::path& path) {
  const std::string extension = LowerExtension(path);
  if (extension == ".wav") {
    return true;
  }
#if defined(_WIN32)
  return extension == ".mp3" || extension == ".flac";
#else
  return false;
#endif
}

std::filesystem::path DefaultMusicFolder() {
#if defined(_WIN32)
  if (const wchar_t* profile = _wgetenv(L"USERPROFILE")) {
    return std::filesystem::path(profile) / "Music";
  }
#endif
  if (const char* home = std::getenv("HOME")) {
    return std::filesystem::path(home) / "Music";
  }
  return std::filesystem::current_path();
}

#if defined(_WIN32)
std::filesystem::path PickMusicFolder() {
  BROWSEINFOW dialog{};
  dialog.hwndOwner = GetActiveWindow();
  dialog.lpszTitle = L"Select a folder containing your music";
  dialog.ulFlags = BIF_RETURNONLYFSDIRS | BIF_USENEWUI;
  PIDLIST_ABSOLUTE selected = SHBrowseForFolderW(&dialog);
  if (!selected) {
    return {};
  }
  wchar_t path[MAX_PATH]{};
  const bool ok = SHGetPathFromIDListW(selected, path) != FALSE;
  CoTaskMemFree(selected);
  return ok ? std::filesystem::path(path) : std::filesystem::path{};
}
#endif

IpodDialog::DecodedTrack DecodeWave(const std::filesystem::path& path) {
  IpodDialog::DecodedTrack decoded;
  Uint8* data = nullptr;
  Uint32 length = 0;
  const std::string utf8_path = rex::path_to_utf8(path);
  if (!SDL_LoadWAV(utf8_path.c_str(), &decoded.spec, &data, &length)) {
    decoded.error = SDL_GetError();
    return decoded;
  }
  if (!data || length == 0) {
    SDL_free(data);
    decoded.error = "WAV track contains no audio data.";
    return decoded;
  }
  if (length > kMaxDecodedBytes) {
    SDL_free(data);
    decoded.error = "WAV track exceeds the 512 MiB safety limit.";
    return decoded;
  }
  decoded.pcm.assign(data, data + length);
  SDL_free(data);
  return decoded;
}

#if defined(_WIN32)
template <typename T>
struct ComReleaser {
  void operator()(T* value) const {
    if (value) {
      value->Release();
    }
  }
};

template <typename T>
using ComPtr = std::unique_ptr<T, ComReleaser<T>>;

IpodDialog::DecodedTrack DecodeWithMediaFoundation(
    const std::filesystem::path& path, const std::atomic<bool>& cancel) {
  IpodDialog::DecodedTrack decoded;
  const HRESULT com_result = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  const bool uninitialize_com = SUCCEEDED(com_result);
  if (FAILED(com_result) && com_result != RPC_E_CHANGED_MODE) {
    decoded.error = "Windows audio decoder could not initialize COM.";
    return decoded;
  }

  if (FAILED(MFStartup(MF_VERSION, MFSTARTUP_LITE))) {
    decoded.error = "Windows Media Foundation could not start.";
    if (uninitialize_com) {
      CoUninitialize();
    }
    return decoded;
  }

  IMFSourceReader* reader_raw = nullptr;
  IMFMediaType* output_raw = nullptr;
  HRESULT hr = MFCreateSourceReaderFromURL(path.c_str(), nullptr, &reader_raw);
  ComPtr<IMFSourceReader> reader(reader_raw);
  if (SUCCEEDED(hr)) {
    hr = MFCreateMediaType(&output_raw);
  }
  ComPtr<IMFMediaType> output_type(output_raw);
  if (SUCCEEDED(hr)) {
    hr = output_type->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
  }
  if (SUCCEEDED(hr)) {
    hr = output_type->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float);
  }
  if (SUCCEEDED(hr)) {
    hr = output_type->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 2);
  }
  if (SUCCEEDED(hr)) {
    hr = output_type->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, 48000);
  }
  if (SUCCEEDED(hr)) {
    hr = output_type->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 32);
  }
  if (SUCCEEDED(hr)) {
    hr = reader->SetStreamSelection(MF_SOURCE_READER_ALL_STREAMS, FALSE);
  }
  if (SUCCEEDED(hr)) {
    hr = reader->SetStreamSelection(MF_SOURCE_READER_FIRST_AUDIO_STREAM, TRUE);
  }
  if (SUCCEEDED(hr)) {
    hr = reader->SetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM,
                                     nullptr, output_type.get());
  }

  if (SUCCEEDED(hr)) {
    decoded.spec.format = SDL_AUDIO_F32LE;
    decoded.spec.freq = 48000;
    decoded.spec.channels = 2;
    for (;;) {
      if (cancel.load(std::memory_order_relaxed)) {
        decoded.error = "Playback request cancelled.";
        break;
      }
      DWORD stream_index = 0;
      DWORD flags = 0;
      LONGLONG timestamp = 0;
      IMFSample* sample_raw = nullptr;
      hr = reader->ReadSample(MF_SOURCE_READER_FIRST_AUDIO_STREAM, 0,
                              &stream_index, &flags, &timestamp, &sample_raw);
      ComPtr<IMFSample> sample(sample_raw);
      if (FAILED(hr)) {
        break;
      }
      if ((flags & MF_SOURCE_READERF_ENDOFSTREAM) != 0) {
        break;
      }
      if (!sample) {
        continue;
      }

      IMFMediaBuffer* buffer_raw = nullptr;
      hr = sample->ConvertToContiguousBuffer(&buffer_raw);
      ComPtr<IMFMediaBuffer> buffer(buffer_raw);
      if (FAILED(hr)) {
        break;
      }
      BYTE* bytes = nullptr;
      DWORD current_length = 0;
      hr = buffer->Lock(&bytes, nullptr, &current_length);
      if (FAILED(hr)) {
        break;
      }
      const size_t old_size = decoded.pcm.size();
      if (old_size > kMaxDecodedBytes || current_length > kMaxDecodedBytes - old_size) {
        buffer->Unlock();
        decoded.error = "Decoded track exceeds the 512 MiB safety limit.";
        break;
      }
      if (current_length != 0) {
        decoded.pcm.insert(decoded.pcm.end(), bytes, bytes + current_length);
      }
      buffer->Unlock();
    }
  }

  MFShutdown();
  if (uninitialize_com) {
    CoUninitialize();
  }
  if (decoded.error.empty() && FAILED(hr)) {
    decoded.error = "Windows could not decode this track. Check that its codec is available.";
  }
  if (decoded.error.empty() && decoded.pcm.empty()) {
    decoded.error = "The audio file contains no decoded samples.";
  }
  return decoded;
}
#endif

IpodDialog::DecodedTrack DecodeTrack(const std::filesystem::path& path,
                                     const std::atomic<bool>& cancel) {
  if (LowerExtension(path) == ".wav") {
    return DecodeWave(path);
  }
#if defined(_WIN32)
  return DecodeWithMediaFoundation(path, cancel);
#else
  IpodDialog::DecodedTrack decoded;
  decoded.error = "This build can play WAV files. MP3 and FLAC decoding is available in the Windows build.";
  return decoded;
#endif
}

}  // namespace

IpodDialog::IpodDialog(rex::ui::ImGuiDrawer* drawer,
                       std::function<void(bool)> visibility_changed)
    : ImGuiDialog(drawer), visibility_changed_(std::move(visibility_changed)) {
  const std::string root = rex::path_to_utf8(DefaultMusicFolder());
  std::snprintf(music_root_, sizeof(music_root_), "%s", root.c_str());
}

IpodDialog::~IpodDialog() {
  CancelDecoder();
  StopPlayback();
}

void IpodDialog::Show() {
  visible_ = true;
  SetDrawActive(true);
  if (visibility_changed_) {
    visibility_changed_(true);
  }
}

void IpodDialog::Hide() {
  if (!visible_) {
    return;
  }
  visible_ = false;
  SetDrawActive(false);
  if (visibility_changed_) {
    visibility_changed_(false);
  }
}

void IpodDialog::Toggle() {
  if (visible_) {
    Hide();
  } else {
    Show();
  }
}

void IpodDialog::ScanLibrary() {
  CancelDecoder();
  StopPlayback();
  const std::filesystem::path root = std::filesystem::u8path(music_root_);
  std::error_code ec;
  if (!std::filesystem::is_directory(root, ec) || ec) {
    tracks_.clear();
    status_ = "The selected folder does not exist or cannot be read.";
    return;
  }

  std::vector<Track> found;
  std::filesystem::recursive_directory_iterator it(
      root, std::filesystem::directory_options::skip_permission_denied, ec);
  const std::filesystem::recursive_directory_iterator end;
  for (; it != end; it.increment(ec)) {
    if (ec) {
      ec.clear();
      continue;
    }
    std::error_code entry_ec;
    if (!it->is_regular_file(entry_ec) || entry_ec || !IsSupportedTrack(it->path())) {
      continue;
    }
    found.push_back({it->path(), rex::path_to_utf8(it->path().stem())});
  }
  std::sort(found.begin(), found.end(), [](const Track& a, const Track& b) {
    return a.title < b.title;
  });
  tracks_ = std::move(found);
  selected_index_ = 0;
  if (tracks_.empty()) {
#if defined(_WIN32)
    status_ = "No WAV, MP3, or FLAC tracks found.";
#else
    status_ = "No WAV tracks found. MP3 and FLAC are enabled in the Windows build.";
#endif
  } else {
    status_ = std::to_string(tracks_.size()) + " local tracks found.";
  }
}

void IpodDialog::CancelDecoder() {
  cancel_decode_.store(true, std::memory_order_relaxed);
  if (decoder_thread_.joinable()) {
    decoder_thread_.join();
  }
  decode_ready_.store(false, std::memory_order_relaxed);
  std::lock_guard<std::mutex> lock(decode_mutex_);
  decode_result_.reset();
}

void IpodDialog::BeginTrack(size_t index) {
  if (index >= tracks_.size()) {
    return;
  }
  CancelDecoder();
  StopPlayback();
  selected_index_ = index;
  decode_track_index_ = index;
  cancel_decode_.store(false, std::memory_order_relaxed);
  const std::filesystem::path path = tracks_[index].path;
  status_ = "Decoding " + tracks_[index].title + "...";
  decoder_thread_ = std::thread([this, path, index]() {
    DecodedTrack decoded = DecodeTrack(path, cancel_decode_);
    {
      std::lock_guard<std::mutex> lock(decode_mutex_);
      decode_result_ = std::move(decoded);
      decode_track_index_ = index;
    }
    decode_ready_.store(true, std::memory_order_release);
  });
}

void IpodDialog::PollDecoder() {
  if (!decode_ready_.exchange(false, std::memory_order_acquire)) {
    return;
  }
  if (decoder_thread_.joinable()) {
    decoder_thread_.join();
  }
  std::optional<DecodedTrack> decoded;
  size_t index = kNoTrack;
  {
    std::lock_guard<std::mutex> lock(decode_mutex_);
    decoded = std::move(decode_result_);
    decode_result_.reset();
    index = decode_track_index_;
  }
  if (!decoded) {
    return;
  }
  if (!decoded->error.empty()) {
    status_ = decoded->error;
    return;
  }
  StartPlayback(std::move(*decoded), index);
}

void IpodDialog::StartPlayback(DecodedTrack decoded, size_t index) {
  if (index >= tracks_.size()) {
    status_ = "The selected track is no longer in the library.";
    return;
  }
  if (decoded.pcm.empty() || decoded.pcm.size() > static_cast<size_t>(INT_MAX)) {
    status_ = "The decoded track is empty or too large for the audio backend.";
    return;
  }
  stream_ = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK,
                                      &decoded.spec, nullptr, nullptr);
  if (!stream_) {
    status_ = std::string("Could not open audio output: ") + SDL_GetError();
    return;
  }
  constexpr size_t kChunkBytes = 1024 * 1024;
  size_t offset = 0;
  while (offset < decoded.pcm.size()) {
    size_t count = std::min(kChunkBytes, decoded.pcm.size() - offset);
    if (count < decoded.pcm.size() - offset) {
      const size_t frame_bytes = SDL_AUDIO_BYTESIZE(decoded.spec.format) * decoded.spec.channels;
      if (frame_bytes != 0) {
        count -= count % frame_bytes;
      }
    }
    if (!SDL_PutAudioStreamData(stream_, decoded.pcm.data() + offset,
                                static_cast<int>(count))) {
      status_ = std::string("Could not queue audio: ") + SDL_GetError();
      StopPlayback();
      return;
    }
    offset += count;
  }
  SDL_SetAudioStreamGain(stream_, gain_);
  if (!SDL_ResumeAudioStreamDevice(stream_)) {
    status_ = std::string("Could not start audio output: ") + SDL_GetError();
    StopPlayback();
    return;
  }
  playing_index_ = index;
  selected_index_ = index;
  paused_ = false;
  status_ = "Playing: " + tracks_[index].title;
}

void IpodDialog::StopPlayback() {
  if (stream_) {
    SDL_PauseAudioStreamDevice(stream_);
    SDL_DestroyAudioStream(stream_);
    stream_ = nullptr;
  }
  playing_index_ = kNoTrack;
  paused_ = false;
}

void IpodDialog::TogglePlayback() {
  if (!stream_) {
    BeginTrack(selected_index_);
    return;
  }
  if (paused_) {
    if (SDL_ResumeAudioStreamDevice(stream_)) {
      paused_ = false;
      status_ = "Playing: " + tracks_[playing_index_].title;
    }
  } else {
    if (SDL_PauseAudioStreamDevice(stream_)) {
      paused_ = true;
      status_ = "Paused: " + tracks_[playing_index_].title;
    }
  }
}

void IpodDialog::PlayNext(int direction) {
  if (tracks_.empty()) {
    return;
  }
  const size_t base = playing_index_ == kNoTrack ? selected_index_ : playing_index_;
  const size_t count = tracks_.size();
  const size_t next = direction < 0 ? (base + count - 1) % count : (base + 1) % count;
  BeginTrack(next);
}

void IpodDialog::OnDraw(ImGuiIO& io) {
  if (!visible_) {
    return;
  }
  PollDecoder();
  if (stream_ && !paused_ && SDL_GetAudioStreamQueued(stream_) == 0) {
    PlayNext(1);
  }

  bool open = visible_;
  ImGui::SetNextWindowSize(ImVec2(490.0f, 560.0f), ImGuiCond_FirstUseEver);
  if (!ImGui::Begin("SkatePod (Ctrl+Shift+I)", &open, ImGuiWindowFlags_NoCollapse)) {
    ImGui::End();
    if (!open) {
      Hide();
    }
    return;
  }

  ImGui::TextDisabled("Local music player · game files stay untouched");
  ImGui::SetNextItemWidth(-150.0f);
  ImGui::InputText("Music folder", music_root_, sizeof(music_root_));
#if defined(_WIN32)
  ImGui::SameLine();
  if (ImGui::Button("Browse")) {
    const std::filesystem::path selected = PickMusicFolder();
    if (!selected.empty()) {
      const std::string utf8 = rex::path_to_utf8(selected);
      std::snprintf(music_root_, sizeof(music_root_), "%s", utf8.c_str());
    }
  }
#endif
  ImGui::SameLine();
  if (ImGui::Button("Scan")) {
    ScanLibrary();
  }
  ImGui::TextWrapped("%s", status_.c_str());
  if (playing_index_ != kNoTrack && playing_index_ < tracks_.size()) {
    ImGui::SeparatorText("Now playing");
    ImGui::TextWrapped("%s", tracks_[playing_index_].title.c_str());
  }

  ImGui::SeparatorText("Library");
  if (ImGui::BeginChild("##skatepod_tracks", ImVec2(0.0f, 260.0f),
                        ImGuiChildFlags_Borders)) {
    for (size_t i = 0; i < tracks_.size(); ++i) {
      ImGui::PushID(static_cast<int>(i));
      const bool playing = i == playing_index_;
      const std::string label = tracks_[i].title + (playing ? "  [playing]" : "");
      if (ImGui::Selectable(label.c_str(), i == selected_index_)) {
        selected_index_ = i;
        BeginTrack(i);
      }
      ImGui::PopID();
    }
  }
  ImGui::EndChild();

  ImGui::BeginDisabled(tracks_.empty());
  if (ImGui::Button("Previous", ImVec2(110.0f, 0.0f))) {
    PlayNext(-1);
  }
  ImGui::SameLine();
  if (ImGui::Button(stream_ && !paused_ ? "Pause" : "Play", ImVec2(110.0f, 0.0f))) {
    TogglePlayback();
  }
  ImGui::SameLine();
  if (ImGui::Button("Next", ImVec2(110.0f, 0.0f))) {
    PlayNext(1);
  }
  ImGui::SameLine();
  if (ImGui::Button("Stop", ImVec2(70.0f, 0.0f))) {
    CancelDecoder();
    StopPlayback();
    status_ = "Stopped.";
  }
  ImGui::EndDisabled();

  float volume_percent = gain_ * 100.0f;
  if (ImGui::SliderFloat("Volume", &volume_percent, 0.0f, 100.0f, "%.0f%%")) {
    gain_ = volume_percent / 100.0f;
    if (stream_) {
      SDL_SetAudioStreamGain(stream_, gain_);
    }
  }
  ImGui::TextDisabled("Keyboard: Space play/pause · Left/Right previous/next");
  if (ImGui::IsWindowFocused(ImGuiFocusedFlags_RootAndChildWindows) &&
      !io.WantTextInput) {
    if (ImGui::IsKeyPressed(ImGuiKey_Space, false)) {
      TogglePlayback();
    } else if (ImGui::IsKeyPressed(ImGuiKey_LeftArrow, false)) {
      PlayNext(-1);
    } else if (ImGui::IsKeyPressed(ImGuiKey_RightArrow, false)) {
      PlayNext(1);
    }
  }

  ImGui::End();
  if (!open) {
    Hide();
  }
}

}  // namespace skate3
