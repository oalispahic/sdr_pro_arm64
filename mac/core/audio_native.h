// Plays through Core Audio on whatever output is the Mac's default, following it when it changes.
#pragma once
#include "audio.h"

std::unique_ptr<NativePlayer> play_with_core_audio(int read_fd);
