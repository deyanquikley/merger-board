# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased] - 2026-03-18

### Fixed
- Fixed critical `Exec format error` during image upscaling in WSL. (Commit: `2b3d4d1`)
- Implemented `/init` + `PowerShell` bridge for `upscayl-bin.exe` execution in `lib/upscale.sh`.
- Improved robustness for argument handling with spaces in Windows paths when called from WSL subshells.
- Added fail-safe to prevent WSL Out-of-Memory crashes when attempting XFade merging on >15 scenes in `lib/merge_scenes.sh`. (Commit: `c26a875`)
- Implemented an intelligent video skipping mechanism in `lib/video.sh` to prevent re-encoding of existing files when executing the pipeline repeatedly. (Commit: `52cddeb`)
- **Green Screen Narrator Tweaks**: Diagnosed pure `#00FF00` key failure using ImageMagick pixel survey, applied precise `#417F3E` background tracking with ultra-strict `SIM=0.04` and `BLEND=0.02` to perfectly eliminate 'green hair halo' while keeping the subject solid without transparency. (Commits: `ffc7f2c`, `2d18886`, `a2162fc`)

### Optimization
- Implemented **Scene Pipelining**: Transitions system from stage-based batching to independent concurrent scene execution in `lib/folder_process.sh` (Upscale -> Crop -> Video per scene). Initial scene delivery time reduced from ~3 minutes to ~6 seconds.
- Lowered default `PARALLEL_JOBS` from 8 to 3 in `lib/config.sh` to safely manage VRAM usage under the new concurrent Upscayl + NVENC workload.
- Overwrite previous `final_video.mp4` with the audio-ducked BGM version in `lib/bgm.sh` to conserve disk space, rather than generating duplicate 1GB+ files.
- Implemented **Chunked XFade Merging**: Safely processes transitions in batches of `10` (customizable via `XFADE_CHUNK_SIZE` in `lib/config.sh`) to overcome WSL Out-of-Memory limits when combining >15 scenes.
- Added **Audio Padding**: Injected 0.3s of silence at the end of each scene via `apad` filter to prevent narration from being cut abruptly during transitions. (Customizable via `AUDIO_PADDING` in `lib/config.sh`).

## [Unreleased] - 2026-03-15

### Fixed
- Fixed critical quoting issue in `lib/merge_scenes.sh` that broke processing for paths with spaces.
- Fixed report corruption issue by redirecting all log output to stderr in `lib/logging.sh`, `lib/audio.sh`, `lib/upscale.sh`, and `lib/crop.sh`.
- Added natural sort (`ls -V`) for merging scenes to ensure correct numerical order (scene_10 after scene_9).
- Improved robustness of master report parsing in `main_process.sh`.

## [0.2.0] - 2026-03-15

### Added
- **AI Audio Auto-Slicer (Forced Alignment)**: Added `lib/auto_slicer.py` using OpenAI Whisper (`stable-ts`) to fully automate the chunking of arbitrary-length master audio files into 1:1 matching `scene_X.wav` clips based on the raw storyboard text script.
- Integrated **AI Slicer** into `main_process.sh` interactive menu (Option 5), automatically detecting `.txt` scripts and slicing unsynced audio before the video encoding loop begins.
- **Green Screen Narrator Overlay**: Added a new layer 2 video feature (`lib/overlay.sh`). Automatically crops/scales any green screen video to fit the 4K canvas height, chromakeys the green background, mutes its audio, dynamically loops it to match the main video length, and randomly positions it (left/right) per folder project. (`main_process.sh` Option 4).
- Modular architecture: Split monolithic `nomerge.sh` into `lib/` modules.
  - `lib/config.sh`: Centralized configuration.
  - `lib/logging.sh`: Logging and time utilities.
  - `lib/upscale.sh`: Fixed Upscayl CLI integration with `wslpath`.
  - `lib/crop.sh`: Improved cropping logic with source/target flexibility.
  - `lib/audio.sh`: Audio duration and estimation logic.
  - `lib/video.sh`: Refined video encoding and search priority.
  - `lib/rename.sh`: Modular renaming logic.
  - `lib/verification.sh`: Scene completion verification.
  - `lib/folder_process.sh`: Folder-level workflow orchestration.
- New entry point: `main_process.sh`.
- Git repository initialization and commit history.
- `UPSCALE_PARALLEL_JOBS` setting to prevent GPU crashes.
- **Random Image Fallback**: Automatically picks a random image if a specific scene image is missing.

### Fixed
- Upscayl CLI argument issues on Windows/WSL by avoiding `cmd.exe /c` and using direct `.exe` execution with proper path conversion.
- Logical error where cropping original images would overwrite upscaled results.
- Video processing now correctly prioritizes the highest resolution assets.
- Typo in `main_process.sh` where it checked for `identity` instead of `identify` for ImageMagick.
- Added safe Cleanup feature in `lib/cleanup.sh` with output verification before deletion.
- Added Folder Smart Scan in `main_process.sh` to auto-skip incomplete folders.
- Fixed space issues in GNU Parallel calls for upscale and crop modules.

### Changed
- Improved error logging for upscaling failures.
- Added safety pause for `rename.bat` operations on Windows.
