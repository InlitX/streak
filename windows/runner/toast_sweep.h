#ifndef RUNNER_TOAST_SWEEP_H_
#define RUNNER_TOAST_SWEEP_H_

#include <windows.h>

#include <cstdint>
#include <set>
#include <string>
#include <vector>

struct ToastSweep {
  std::set<int64_t> drop;
  bool all = false;
  bool ok = false;
  std::vector<int64_t> live;
};

void RunToastSweep(const std::wstring& aumid, ToastSweep& sweep);

#endif
