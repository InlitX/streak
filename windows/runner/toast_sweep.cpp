#include "toast_sweep.h"

#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.UI.Notifications.h>

#include <cwchar>

using winrt::Windows::UI::Notifications::ScheduledToastNotification;
using winrt::Windows::UI::Notifications::ToastNotificationManager;

namespace {
bool ReadTag(const winrt::hstring& tag, int64_t& id) {
  if (tag.empty()) return false;
  wchar_t* end = nullptr;
  id = std::wcstoll(tag.c_str(), &end, 10);
  return end != nullptr && *end == L'\0';
}
}

void RunToastSweep(const std::wstring& aumid, ToastSweep& sweep) {
  bool apartment = false;
  try {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    apartment = true;
  } catch (...) {
  }
  try {
    auto notifier = ToastNotificationManager::CreateToastNotifier(aumid);
    auto scheduled = notifier.GetScheduledToastNotifications();
    std::set<int64_t> seen;
    const uint32_t count = scheduled.Size();
    for (uint32_t i = count; i > 0; --i) {
      ScheduledToastNotification toast = scheduled.GetAt(i - 1);
      int64_t id = 0;
      const bool known = ReadTag(toast.Tag(), id);
      const bool remove = sweep.all ||
                          (known && (sweep.drop.count(id) > 0 ||
                                     seen.count(id) > 0));
      if (remove) {
        try {
          notifier.RemoveFromSchedule(toast);
        } catch (...) {
        }
        continue;
      }
      if (known) seen.insert(id);
    }
    sweep.live.assign(seen.begin(), seen.end());
    sweep.ok = true;
  } catch (...) {
    sweep.ok = false;
  }
  if (apartment) winrt::uninit_apartment();
}
