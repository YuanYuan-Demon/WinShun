#pragma once

#include "Gesture.h"

#include <atomic>
#include <condition_variable>
#include <mutex>
#include <thread>

namespace gestures {

// One resident child process, one in-flight workflow, never on the hook/UI thread.
class PythonWorker {
public:
    using Done = std::function<void(WorkflowResult)>;
    PythonWorker() = default;
    ~PythonWorker();
    PythonWorker(const PythonWorker&) = delete;
    PythonWorker& operator=(const PythonWorker&) = delete;
    bool submit(Workflow workflow, std::wstring selection, Done done);
    void stop();

private:
    struct Request { Workflow workflow; std::wstring selection; Done done; };
    void loop();
    std::mutex m_mutex;
    std::condition_variable m_ready;
    std::optional<Request> m_request;
    std::thread m_thread;
    std::atomic_bool m_stopping {false};
    bool m_busy = false;
};

} // namespace gestures
