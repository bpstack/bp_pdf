#include "print_channel.h"

#include <commdlg.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cstdint>
#include <string>
#include <variant>
#include <vector>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

const EncodableValue* Find(const EncodableMap& map, const char* key) {
  auto it = map.find(EncodableValue(key));
  return it == map.end() ? nullptr : &it->second;
}

int IntArg(const EncodableMap& map, const char* key) {
  const auto* value = Find(map, key);
  const auto* number = value ? std::get_if<int32_t>(value) : nullptr;
  return number ? *number : 0;
}

std::wstring StringArg(const EncodableMap& map, const char* key) {
  const auto* value = Find(map, key);
  const auto* text = value ? std::get_if<std::string>(value) : nullptr;
  if (!text || text->empty()) return L"";
  const int size = static_cast<int>(text->size());
  const int length =
      MultiByteToWideChar(CP_UTF8, 0, text->data(), size, nullptr, 0);
  std::wstring wide(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text->data(), size, wide.data(), length);
  return wide;
}

}  // namespace

PrintChannel::PrintChannel(flutter::BinaryMessenger* messenger, HWND owner)
    : owner_(owner),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "bp_pdf/print",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    Handle(call, std::move(result));
  });
}

PrintChannel::~PrintChannel() {
  channel_->SetMethodCallHandler(nullptr);
  Abort();
}

void PrintChannel::Handle(const flutter::MethodCall<EncodableValue>& call,
                          Result result) {
  const auto* map = std::get_if<EncodableMap>(call.arguments());
  // By reference: a page carries tens of megabytes of pixels.
  const EncodableMap empty;
  const EncodableMap& args = map ? *map : empty;
  if (call.method_name() == "begin") {
    Begin(args, std::move(result));
  } else if (call.method_name() == "page") {
    Page(args, std::move(result));
  } else if (call.method_name() == "end") {
    const bool ok = dc_ != nullptr && EndDoc(dc_) > 0;
    if (dc_) {
      DeleteDC(dc_);
      dc_ = nullptr;
    }
    ok ? result->Success() : result->Error("print", "EndDoc failed");
  } else if (call.method_name() == "abort") {
    Abort();
    result->Success();
  } else {
    result->NotImplemented();
  }
}

void PrintChannel::Begin(const EncodableMap& args, Result result) {
  if (dc_) {
    result->Error("print", "A print job is already running");
    return;
  }
  const int page_count = std::clamp(IntArg(args, "pageCount"), 1, 0xFFFF);

  PRINTDLGW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = owner_;
  dialog.Flags = PD_RETURNDC | PD_USEDEVMODECOPIESANDCOLLATE | PD_NOSELECTION;
  dialog.nCopies = 1;
  dialog.nMinPage = 1;
  dialog.nMaxPage = static_cast<WORD>(page_count);
  dialog.nFromPage = 1;
  dialog.nToPage = static_cast<WORD>(page_count);

  const BOOL accepted = PrintDlgW(&dialog);
  if (dialog.hDevMode) GlobalFree(dialog.hDevMode);
  if (dialog.hDevNames) GlobalFree(dialog.hDevNames);
  if (!accepted) {
    const DWORD error = CommDlgExtendedError();
    if (dialog.hDC) DeleteDC(dialog.hDC);
    if (error == 0) {
      result->Success();  // cancelled
    } else {
      result->Error("print", "PrintDlg failed: " + std::to_string(error));
    }
    return;
  }
  dc_ = dialog.hDC;

  const std::wstring name = StringArg(args, "name");
  DOCINFOW info = {};
  info.cbSize = sizeof(info);
  info.lpszDocName = name.c_str();
  if (StartDocW(dc_, &info) <= 0) {
    // "Microsoft Print to PDF" asks for a file name here; cancelling that
    // dialog also lands in this branch.
    const DWORD error = GetLastError();
    DeleteDC(dc_);
    dc_ = nullptr;
    if (error == ERROR_CANCELLED || error == ERROR_PRINT_CANCELLED) {
      result->Success();
    } else {
      result->Error("print", "StartDoc failed: " + std::to_string(error));
    }
    return;
  }

  const bool range = (dialog.Flags & PD_PAGENUMS) != 0;
  result->Success(EncodableValue(EncodableMap{
      {EncodableValue("width"), EncodableValue(GetDeviceCaps(dc_, HORZRES))},
      {EncodableValue("height"), EncodableValue(GetDeviceCaps(dc_, VERTRES))},
      {EncodableValue("dpiX"), EncodableValue(GetDeviceCaps(dc_, LOGPIXELSX))},
      {EncodableValue("dpiY"), EncodableValue(GetDeviceCaps(dc_, LOGPIXELSY))},
      {EncodableValue("from"),
       EncodableValue(range ? static_cast<int>(dialog.nFromPage) : 1)},
      {EncodableValue("to"),
       EncodableValue(range ? static_cast<int>(dialog.nToPage) : page_count)},
  }));
}

void PrintChannel::Page(const EncodableMap& args, Result result) {
  const auto* value = Find(args, "pixels");
  const auto* pixels =
      value ? std::get_if<std::vector<uint8_t>>(value) : nullptr;
  const int width = IntArg(args, "pixelWidth");
  const int height = IntArg(args, "pixelHeight");
  if (!dc_ || !pixels || width <= 0 || height <= 0 ||
      pixels->size() < static_cast<size_t>(width) * height * 4) {
    result->Error("print", "Invalid page");
    return;
  }

  BITMAPINFO bitmap = {};
  bitmap.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bitmap.bmiHeader.biWidth = width;
  bitmap.bmiHeader.biHeight = -height;  // top-down BGRA
  bitmap.bmiHeader.biPlanes = 1;
  bitmap.bmiHeader.biBitCount = 32;
  bitmap.bmiHeader.biCompression = BI_RGB;

  bool ok = StartPage(dc_) > 0;
  if (ok) {
    SetStretchBltMode(dc_, HALFTONE);
    SetBrushOrgEx(dc_, 0, 0, nullptr);
    const int lines = StretchDIBits(
        dc_, IntArg(args, "x"), IntArg(args, "y"), IntArg(args, "width"),
        IntArg(args, "height"), 0, 0, width, height, pixels->data(), &bitmap,
        DIB_RGB_COLORS, SRCCOPY);
    ok = lines != 0 && lines != static_cast<int>(GDI_ERROR);
    ok = EndPage(dc_) > 0 && ok;
  }
  ok ? result->Success() : result->Error("print", "The page was not printed");
}

void PrintChannel::Abort() {
  if (!dc_) return;
  AbortDoc(dc_);
  DeleteDC(dc_);
  dc_ = nullptr;
}
