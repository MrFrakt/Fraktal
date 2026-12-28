// The tray hands ShellExecute a web address or nothing (H48).
#define wWinMain fraktal_tray_main
#include "../../gateway/windows_tray/fraktal_gateway_tray.cpp"
#undef wWinMain
#include "check.h"

int main() {
  for (const wchar_t* good : {L"http://127.0.0.1:8080/", L"https://hmi.local"})
    CHECK(IsWebUrl(good));
  for (const wchar_t* bad :
       {L"", L"http://", L"https://", L"calc.exe", L"C:\\Windows\\notepad.exe",
        L"\\\\host\\share\\a.exe", L"file:///C:/a.exe", L"javascript:alert(1)",
        L"http://a b", L"http://a\"b", L"http://a\nb", L"https://a\\b"})
    CHECK(!IsWebUrl(bad));
  CHECK(!IsWebUrl(L"http://" + std::wstring(3000, L'a')));
  FINISH();
}
