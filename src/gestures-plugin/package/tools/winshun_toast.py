"""Show a Quicker-style notification through the running WinShun gestures plugin.

Copy this file beside your own Python tools, then:
    from winshun_toast import show_toast
    show_toast("120.57KB", kind="result")
    show_toast("[1000] 不含数字", kind="info")
No third-party packages are required.
"""
from __future__ import annotations

import ctypes
from ctypes import wintypes

_WINDOW_CLASS = "WinShun.Gestures.Trail"
_WM_COPYDATA = 0x004A
_COPYDATA_TAG = 0x57535431  # "WST1"
_SMTO_ABORTIFHUNG = 0x0002


class _ToastHeader(ctypes.Structure):
    _fields_ = [
        ("version", ctypes.c_uint32),
        ("kind", ctypes.c_uint32),
        ("duration_ms", ctypes.c_uint32),
        ("text_chars", ctypes.c_uint32),
    ]


class _CopyDataStruct(ctypes.Structure):
    _fields_ = [
        ("dwData", ctypes.c_size_t),
        ("cbData", wintypes.DWORD),
        ("lpData", ctypes.c_void_p),
    ]


def show_toast(text: str, kind: str = "result", duration: int = 5000) -> None:
    """Show text in a stacked toast at the bottom-right of the current monitor.

    Args:
        text: Message body. Newlines are preserved and wrapped automatically.
        kind: "info" (orange status/error) or "result" (blue result).
        duration: Display time in milliseconds, from 500 to 60000.
    Raises:
        RuntimeError: WinShun's gestures plugin is not running or did not accept it.
        ValueError: Invalid kind, duration, or message length.
    """
    if not isinstance(text, str) or not text.strip():
        raise ValueError("text must be a non-empty string")
    kinds = {"info": 0, "error": 0, "result": 1}
    if kind not in kinds:
        raise ValueError("kind must be 'info' or 'result'")
    if not 500 <= int(duration) <= 60000:
        raise ValueError("duration must be between 500 and 60000 milliseconds")

    encoded = text.encode("utf-16-le")
    text_chars = len(encoded) // 2
    if text_chars > 4096:
        raise ValueError("text is too long (maximum 4096 UTF-16 characters)")

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    user32.FindWindowW.argtypes = (wintypes.LPCWSTR, wintypes.LPCWSTR)
    user32.FindWindowW.restype = wintypes.HWND
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.GetConsoleWindow.argtypes = ()
    kernel32.GetConsoleWindow.restype = wintypes.HWND
    user32.SendMessageTimeoutW.argtypes = (
        wintypes.HWND,
        wintypes.UINT,
        ctypes.c_size_t,
        ctypes.c_ssize_t,
        wintypes.UINT,
        wintypes.UINT,
        ctypes.POINTER(ctypes.c_size_t),
    )
    user32.SendMessageTimeoutW.restype = ctypes.c_size_t

    hwnd = user32.FindWindowW(_WINDOW_CLASS, None)
    if not hwnd:
        raise RuntimeError("WinShun 鼠标手势插件未运行，或尚未启用")
    # Hidden scripts may have no console window. The receiver does not use wParam.
    sender = kernel32.GetConsoleWindow() or 0

    header = _ToastHeader(1, kinds[kind], int(duration), text_chars)
    payload_size = ctypes.sizeof(header) + len(encoded) + 2
    payload = ctypes.create_string_buffer(payload_size)
    ctypes.memmove(ctypes.addressof(payload), ctypes.byref(header), ctypes.sizeof(header))
    ctypes.memmove(ctypes.addressof(payload) + ctypes.sizeof(header), encoded, len(encoded))

    copy_data = _CopyDataStruct(_COPYDATA_TAG, payload_size, ctypes.cast(payload, ctypes.c_void_p))
    reply = ctypes.c_size_t()
    sent = user32.SendMessageTimeoutW(
        hwnd,
        _WM_COPYDATA,
        sender,
        ctypes.addressof(copy_data),
        _SMTO_ABORTIFHUNG,
        1000,
        ctypes.byref(reply),
    )
    if not sent:
        error = ctypes.get_last_error()
        raise RuntimeError(f"WinShun 没有响应通知请求（Windows 错误 {error}）")
    if reply.value != 1:
        raise RuntimeError("WinShun 拒绝了通知消息")
