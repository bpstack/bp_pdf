#ifndef RUNNER_PRINT_CHANNEL_H_
#define RUNNER_PRINT_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// Prints page bitmaps through the system print dialog.
//
// The `printing` plugin is not used on Windows because it shares pdfium.dll
// with the viewer and calls FPDF_DestroyLibrary() after each job, which pulls
// the engine from under the open document. Here Dart renders the pages and
// this class only hands the pixels to GDI.
class PrintChannel {
 public:
  PrintChannel(flutter::BinaryMessenger* messenger, HWND owner);
  ~PrintChannel();

 private:
  using Result = std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>;

  void Handle(const flutter::MethodCall<flutter::EncodableValue>& call,
              Result result);
  // Shows the dialog and starts the job. Replies null if cancelled.
  void Begin(const flutter::EncodableMap& args, Result result);
  void Page(const flutter::EncodableMap& args, Result result);
  void Abort();

  HWND owner_;
  HDC dc_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_PRINT_CHANNEL_H_
