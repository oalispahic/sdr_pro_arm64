// Given to every C++ file of the original by the build (see flags() in ./sdr), so it builds on macOS as it is.
#pragma once
#include <sys/socket.h>

// Linux names for what macOS does otherwise. SIGPIPE is ignored for the whole app and the tests, so a
// socket closed at the far end gives an error instead of ending the program.
#ifndef SOCK_CLOEXEC
#define SOCK_CLOEXEC 0
#endif
#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif
