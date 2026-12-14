#pragma once

#include <windows.h>

#include <cstdint>
#include <cstring>
#include <optional>
#include <string>

namespace gestures {

// WM_COPYDATA protocol used by package/tools/winshun_toast.py.
// The payload is this fixed header followed by UTF-16 text and a terminator.
inline constexpr ULONG_PTR kToastCopyDataTag = 0x57535431; // "WST1"

enum class ToastKind : std::uint32_t { Info = 0, Result = 1 };

struct ToastWireHeader {
    std::uint32_t version = 1;
    std::uint32_t kind = 0;
    std::uint32_t durationMs = 5000;
    std::uint32_t textChars = 0; // UTF-16 code units, excluding the terminator
};

struct ToastMessage {
    ToastKind kind = ToastKind::Result;
    UINT durationMs = 5000;
    std::wstring text;
};

inline std::optional<ToastMessage> toastMessageFromCopyData(const COPYDATASTRUCT* data)
{
    if (!data || data->dwData != kToastCopyDataTag || !data->lpData || data->cbData < sizeof(ToastWireHeader) + sizeof(wchar_t))
        return std::nullopt;

    ToastWireHeader header;
    std::memcpy(&header, data->lpData, sizeof header);
    if (header.version != 1 || header.kind > static_cast<std::uint32_t>(ToastKind::Result)
        || header.durationMs < 500 || header.durationMs > 60000 || header.textChars == 0 || header.textChars > 4096)
        return std::nullopt;

    const std::size_t expected = sizeof header + (static_cast<std::size_t>(header.textChars) + 1) * sizeof(wchar_t);
    if (data->cbData != expected)
        return std::nullopt;

    const auto* text = reinterpret_cast<const wchar_t*>(static_cast<const unsigned char*>(data->lpData) + sizeof header);
    if (text[header.textChars] != L'\0')
        return std::nullopt;
    const std::wstring value(text, header.textChars);
    if (value.find(L'\0') != std::wstring::npos)
        return std::nullopt;

    return ToastMessage {static_cast<ToastKind>(header.kind), header.durationMs, value};
}

} // namespace gestures
