"""Internal QuickPanel Python worker; stdout is a JSON-lines protocol.

Scripts are trusted user-authored code, NOT a sandbox. Each step gets fresh
globals (input_text and result); imported modules and compiled code can be reused.
"""
import contextlib
import functools
import io
import json
import sys
import traceback

MAX_WIRE = 2 * 1024 * 1024
MAX_TEXT = 65536


class LimitedText(io.TextIOBase):
    """Discard script stdout/stderr rather than corrupting the transport."""
    def write(self, text):
        return len(text)


@functools.lru_cache(maxsize=64)
def compile_code(code):
    return compile(code, "<QuickPanel Python>", "exec")


def execute(request):
    code, value = request["code"], request["input"]
    if not isinstance(code, str) or not isinstance(value, str):
        raise ValueError("code and input must be strings")
    if len(code) > MAX_TEXT or len(value) > MAX_TEXT:
        raise ValueError("input or code too long")
    scope = {"__name__": "__quickpanel__", "input_text": value}
    stdin = sys.stdin
    try:
        sys.stdin = io.StringIO("")
        with contextlib.redirect_stdout(LimitedText()), contextlib.redirect_stderr(LimitedText()):
            exec(compile_code(code), scope)
            if "result" not in scope:
                raise ValueError("Assign the output to result")
            output = str(scope["result"])
    finally:
        sys.stdin = stdin
    if len(output.encode("utf-16-le")) // 2 > MAX_TEXT:
        raise ValueError("result exceeds 65536 UTF-16 units")
    return {"ok": True, "result": output}


def main():
    source, wire = sys.stdin.buffer, sys.stdout.buffer
    while True:
        line = source.readline(MAX_WIRE + 1)
        if not line or len(line) > MAX_WIRE:
            return
        try:
            response = execute(json.loads(line))
        except BaseException as exc:
            detail = "".join(traceback.format_exception(type(exc), exc, exc.__traceback__, limit=6))
            response = {"ok": False, "error": detail[-4096:]}
        wire.write(json.dumps(response, ensure_ascii=True).encode("ascii") + b"\n")
        wire.flush()


if __name__ == "__main__":
    main()
