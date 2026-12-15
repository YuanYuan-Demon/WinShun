#include "PythonWorker.h"

#include "winshun.h"
#include <windows.h>

#include <algorithm>
#include <cstddef>
#include <string>
#include <vector>

namespace gestures {
namespace {

constexpr ULONGLONG kTimeoutMs = 30000;
constexpr std::size_t kMaxWire = 2 * 1024 * 1024;

struct Handle {
    HANDLE value = nullptr;
    Handle() = default;
    ~Handle() { reset(); }
    Handle(const Handle&) = delete;
    Handle& operator=(const Handle&) = delete;
    void reset(HANDLE next = nullptr)
    {
        if (value && value != INVALID_HANDLE_VALUE) ::CloseHandle(value);
        value = next;
    }
    explicit operator bool() const { return value && value != INVALID_HANDLE_VALUE; }
};

bool normalUser()
{
    Handle token;
    TOKEN_ELEVATION elevation {};
    DWORD size = 0;
    return ::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token.value)
        && ::GetTokenInformation(token.value, TokenElevation, &elevation, sizeof elevation, &size)
        && !elevation.TokenIsElevated;
}

std::wstring workerScript()
{
    wchar_t exe[32768] {};
    const DWORD n = ::GetModuleFileNameW(nullptr, exe, static_cast<DWORD>(std::size(exe)));
    if (!n || n >= std::size(exe))
        return {};
    std::wstring path(exe, n);
    const auto slash = path.find_last_of(L"\\/");
    return slash == std::wstring::npos ? std::wstring() : path.substr(0, slash + 1) + L"tools\\action_worker.py";
}

std::wstring findProgram(const wchar_t* name, bool includeWindows)
{
    // An explicit search path: never implicitly search the plugin's working directory.
    std::wstring path = winshun::wide(winshun::env("PATH"));
    if (includeWindows) {
        wchar_t windows[32768] {};
        const UINT n = ::GetWindowsDirectoryW(windows, static_cast<UINT>(std::size(windows)));
        if (n && n < std::size(windows))
            path = std::wstring(windows, n) + L";" + path;
    }
    if (path.empty()) return {};
    wchar_t found[32768] {};
    const DWORD n = ::SearchPathW(path.c_str(), name, nullptr, static_cast<DWORD>(std::size(found)), found, nullptr);
    return n && n < std::size(found) ? std::wstring(found, n) : std::wstring();
}

struct Attributes {
    LPPROC_THREAD_ATTRIBUTE_LIST list = nullptr;
    std::vector<std::byte> bytes;
    ~Attributes() { if (list) ::DeleteProcThreadAttributeList(list); }
    bool init(HANDLE* handles, std::size_t count)
    {
        SIZE_T size = 0;
        ::InitializeProcThreadAttributeList(nullptr, 1, 0, &size);
        if (!size) return false;
        bytes.resize(size);
        auto* p = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(bytes.data());
        if (!::InitializeProcThreadAttributeList(p, 1, 0, &size)) return false;
        list = p;
        return ::UpdateProcThreadAttribute(list, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
            handles, count * sizeof(HANDLE), nullptr, nullptr) != FALSE;
    }
};

class Process {
public:
    explicit Process(const std::atomic_bool& stopping) : m_stopping(stopping) {}
    ~Process() { close(); }
    std::optional<std::wstring> execute(std::wstring_view code, std::wstring_view input, std::wstring& error, std::wstring& log)
    {
        if (m_stopping) { error = L"Python runtime stopped"; return std::nullopt; }
        if (!m_job && !start(error))
            return std::nullopt;
        const std::string request = winshun::Json(winshun::Json::Object {
            {"code", winshun::utf8(std::wstring(code))}, {"input", winshun::utf8(std::wstring(input))}
        }).dump() + "\n";
        if (request.size() > kMaxWire) { error = L"Python request too large"; return std::nullopt; }
        const ULONGLONG deadline = ::GetTickCount64() + kTimeoutMs;
        // The writer is cancellable: even a child that stops reading cannot block shutdown.
        std::atomic_bool done {false}, wrote {false};
        std::thread writer([&] {
            DWORD count = 0;
            wrote = ::WriteFile(m_input.value, request.data(), static_cast<DWORD>(request.size()), &count, nullptr)
                && count == request.size();
            done = true;
        });
        while (!done && !m_stopping && ::GetTickCount64() < deadline)
            ::Sleep(5);
        if (!done) {
            // Kill the whole child job before joining a possibly blocked write.
            ::TerminateJobObject(m_job.value, 1);
            ::CancelSynchronousIo(writer.native_handle());
        }
        writer.join();
        if (!wrote || m_stopping || ::GetTickCount64() >= deadline)
            return fail(error, m_stopping ? L"Python runtime stopped" : L"Python write failed or timed out");
        std::string response;
        while (!m_stopping && ::GetTickCount64() < deadline) {
            DWORD available = 0;
            if (!::PeekNamedPipe(m_output.value, nullptr, 0, nullptr, &available, nullptr))
                return fail(error, L"Python worker exited or its pipe was closed");
            if (!available) { ::Sleep(5); continue; }
            char buffer[8192];
            DWORD read = 0;
            if (!::ReadFile(m_output.value, buffer, std::min<DWORD>(available, sizeof buffer), &read, nullptr) || !read)
                return fail(error, L"Cannot read Python response");
            response.append(buffer, read);
            if (response.size() > kMaxWire)
                return fail(error, L"Python response too large");
            const auto newline = response.find('\n');
            if (newline == std::string::npos) continue;
            if (newline + 1 != response.size())
                return fail(error, L"Unexpected data from Python worker");
            const auto json = winshun::Json::parse(response.substr(0, newline));
            if (!json || !json->isObject() || !(*json)["ok"].isBool())
                return fail(error, L"Invalid Python response");
            const auto appendLog = [&](const char* key, const wchar_t* label) {
                const auto value = winshun::wide((*json)[key].toString());
                if (value.empty() || log.size() >= 32768)
                    return;
                if (!log.empty()) log += L"\n";
                log += label;
                log += value;
                if (log.size() > 32768)
                    log.resize(32768);
            };
            appendLog("stdout", L"[stdout]\n");
            appendLog("stderr", L"[stderr]\n");
            if (!(*json)["ok"].toBool()) {
                error = winshun::wide((*json)["error"].toString());
                if (error.empty()) error = L"Python execution failed";
                return std::nullopt;
            }
            if (!(*json)["result"].isString())
                return fail(error, L"Missing Python result");
            return winshun::wide((*json)["result"].toString());
        }
        return fail(error, m_stopping ? L"Python runtime stopped" : L"Python step timed out (30 seconds)");
    }

private:
    bool start(std::wstring& error)
    {
        close();
        if (!normalUser()) {
            error = L"Python actions require WinShun to run without administrator elevation";
            return false;
        }
        std::wstring exe = findProgram(L"py.exe", true);
        const bool launcher = !exe.empty();
        if (!launcher) exe = findProgram(L"python.exe", false);
        if (exe.empty()) { error = L"Python 3 not found. Install Python or add it to PATH."; return false; }
        const auto script = workerScript();
        if (script.empty() || ::GetFileAttributesW(script.c_str()) == INVALID_FILE_ATTRIBUTES) {
            error = L"Missing tools/action_worker.py; reinstall the QuickPanel plugin";
            return false;
        }
        SECURITY_ATTRIBUTES security {sizeof security, nullptr, TRUE};
        Handle childInput, childOutput, childError;
        if (!::CreatePipe(&childInput.value, &m_input.value, &security, 65536)
            || !::CreatePipe(&m_output.value, &childOutput.value, &security, 65536)
            || !::SetHandleInformation(m_input.value, HANDLE_FLAG_INHERIT, 0)
            || !::SetHandleInformation(m_output.value, HANDLE_FLAG_INHERIT, 0)) {
            close(); error = L"Cannot create Python pipes"; return false;
        }
        childError.reset(::CreateFileW(L"NUL", GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
            &security, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
        if (!childError) { close(); error = L"Cannot open Python stderr"; return false; }
        HANDLE handles[] {childInput.value, childOutput.value, childError.value};
        Attributes attrs;
        if (!attrs.init(handles, std::size(handles))) { close(); error = L"Cannot configure Python process handles"; return false; }

        m_job.reset(::CreateJobObjectW(nullptr, nullptr));
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits {};
        limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        if (!m_job || !::SetInformationJobObject(m_job.value, JobObjectExtendedLimitInformation, &limits, sizeof limits)) {
            close(); error = L"Cannot create Python process job"; return false;
        }
        STARTUPINFOEXW start {};
        start.StartupInfo.cb = sizeof start;
        start.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
        start.StartupInfo.hStdInput = childInput.value;
        start.StartupInfo.hStdOutput = childOutput.value;
        start.StartupInfo.hStdError = childError.value;
        start.lpAttributeList = attrs.list;
        PROCESS_INFORMATION process {};
        std::wstring command = L"\"" + exe + L"\"" + (launcher ? L" -3" : L"")
            + L" -u -X utf8 \"" + script + L"\"";
        const auto workdir = script.substr(0, script.find_last_of(L"\\/"));
        if (!::CreateProcessW(exe.c_str(), command.data(), nullptr, nullptr, TRUE,
            CREATE_NO_WINDOW | CREATE_SUSPENDED | EXTENDED_STARTUPINFO_PRESENT, nullptr, workdir.c_str(),
            &start.StartupInfo, &process)) {
            const DWORD code = ::GetLastError();
            close(); error = L"Cannot start Python (Windows error " + std::to_wstring(code) + L")"; return false;
        }
        Handle child, thread;
        child.reset(process.hProcess);
        thread.reset(process.hThread);
        if (!::AssignProcessToJobObject(m_job.value, child.value) || ::ResumeThread(thread.value) == DWORD(-1)) {
            ::TerminateProcess(child.value, 1);
            close(); error = L"Cannot start Python in its managed job"; return false;
        }
        return true;
    }

    std::optional<std::wstring> fail(std::wstring& error, const wchar_t* message)
    {
        close();
        error = message;
        return std::nullopt;
    }
    void close()
    {
        m_job.reset(); // KILL_ON_JOB_CLOSE also terminates descendants of the Python launcher.
        m_input.reset();
        m_output.reset();
    }
    const std::atomic_bool& m_stopping;
    Handle m_job, m_input, m_output;
};

} // namespace

PythonWorker::~PythonWorker() { stop(); }

bool PythonWorker::submit(Workflow workflow, std::wstring selection, Done done)
{
    const std::lock_guard lock(m_mutex);
    if (m_stopping || m_busy)
        return false;
    m_request = Request {std::move(workflow), std::move(selection), std::move(done)};
    m_busy = true;
    if (!m_thread.joinable())
        m_thread = std::thread([this] { loop(); });
    m_ready.notify_one();
    return true;
}

void PythonWorker::stop()
{
    {
        const std::lock_guard lock(m_mutex);
        m_stopping = true;
        m_request.reset();
    }
    m_ready.notify_one();
    if (m_thread.joinable())
        m_thread.join();
}

void PythonWorker::loop()
{
    Process process(m_stopping);
    for (;;) {
        std::optional<Request> request;
        {
            std::unique_lock lock(m_mutex);
            m_ready.wait(lock, [this] { return m_stopping || m_request.has_value(); });
            if (m_stopping) return;
            request = std::move(m_request);
            m_request.reset();
        }
        WorkflowResult result;
        std::wstring log;
        try {
            result = evaluateWorkflow(request->workflow, request->selection,
                [&](std::wstring_view code, std::wstring_view input, std::wstring& error) {
                    return process.execute(code, input, error, log);
                });
        } catch (...) {
            result.error = L"Python workflow runtime error";
        }
        result.log = std::move(log);
        {
            const std::lock_guard lock(m_mutex);
            m_busy = false;
        }
        if (!m_stopping && request->done)
            request->done(std::move(result));
    }
}

} // namespace gestures
