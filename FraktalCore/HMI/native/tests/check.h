#pragma once
#include <cstdio>

inline int g_failures = 0;
#define CHECK(condition)                                               \
  do {                                                                 \
    if (!(condition)) {                                                \
      ++g_failures;                                                    \
      std::printf("%s:%d: %s\n", __FILE__, __LINE__, #condition);      \
    }                                                                  \
  } while (false)
#define FINISH()                                                       \
  do {                                                                 \
    std::printf("%d failure(s)\n", g_failures);                        \
    return g_failures ? 1 : 0;                                         \
  } while (false)
