#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

public enum ProcessKiller {
    /// Sends SIGTERM (root first, so frameworks can shut down their workers cleanly),
    /// waits `grace`, then SIGKILLs whatever is still alive.
    /// Only touches processes owned by the current user.
    public static func terminate(pids: [pid_t], root: pid_t? = nil, grace: Duration = .seconds(3)) async {
        let me = getpid()
        let uid = getuid()
        let targets = pids.filter { pid in
            guard pid > 1, pid != me, let info = LibProc.bsdInfo(pid) else { return false }
            return info.uid == uid
        }
        guard !targets.isEmpty else { return }

        if let root, targets.contains(root) { kill(root, SIGTERM) }
        for pid in targets where pid != root { kill(pid, SIGTERM) }

        try? await Task.sleep(for: grace)
        for pid in targets where kill(pid, 0) == 0 {
            kill(pid, SIGKILL)
        }
    }
}
