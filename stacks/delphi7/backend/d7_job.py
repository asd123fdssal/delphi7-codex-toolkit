"""Windows job lifecycle only. No launch API and no file isolation claim."""
import ctypes as c
from ctypes import wintypes as w
from time import monotonic, sleep

from .d7_paths import _api, _close, check, Rejected

_create = _api("CreateJobObjectW", w.HANDLE, c.c_void_p, w.LPCWSTR)
_set = _api("SetInformationJobObject", w.BOOL, w.HANDLE, c.c_int, c.c_void_p, w.DWORD)
_query = _api("QueryInformationJobObject", w.BOOL, w.HANDLE, c.c_int, c.c_void_p, w.DWORD, c.c_void_p)
_terminate = _api("TerminateJobObject", w.BOOL, w.HANDLE, w.UINT)
_wait = _api("WaitForSingleObject", w.DWORD, w.HANDLE, w.DWORD)
_exit = _api("GetExitCodeProcess", w.BOOL, w.HANDLE, c.POINTER(w.DWORD))
_times = _api("GetProcessTimes", w.BOOL, w.HANDLE, *([c.POINTER(c.c_ulonglong)] * 4))


class Limits(c.Structure):
    _fields_ = [("user", c.c_int64 * 2), ("flags", w.DWORD), ("working", c.c_size_t * 2),
                ("processes", w.DWORD), ("affinity", c.c_size_t), ("priority", w.DWORD * 2),
                ("io", c.c_uint64 * 6), ("memory", c.c_size_t * 4)]


class Accounting(c.Structure):
    _fields_ = [("times", c.c_int64 * 4), ("faults", w.DWORD), ("total", w.DWORD),
                ("active", w.DWORD), ("terminated", w.DWORD)]


class Job:
    def __enter__(self):
        self.handle = _create(None, None)
        if not self.handle:
            raise c.WinError(c.get_last_error())
        limits = Limits()
        limits.flags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if not _set(self.handle, 9, c.byref(limits), c.sizeof(limits)):
            err = c.get_last_error()
            _close(self.handle)
            raise c.WinError(err)
        return self

    def __exit__(self, *_):
        check(_close(self.handle), "jobCloseFailed")

    def stats(self):
        stats = Accounting()
        check(_query(self.handle, 1, c.byref(stats), c.sizeof(stats), None), "jobStatusUnknown")
        return stats

    def collect(self, process, pid, deadline, cancel, overflow):
        receipt = {"pid": pid, "creationFileTime": None, "exitCode": None,
                   "termination": "terminationUnknown", "terminationError": None,
                   "totalProcesses": None, "activeProcesses": None}
        try:
            self._observe(process, deadline, cancel, overflow, receipt)
        except (OSError, Rejected) as exc:
            receipt["terminationError"] = str(exc) if isinstance(exc, Rejected) else "jobApiFailure"
        return receipt

    def _observe(self, process, deadline, cancel, overflow, receipt):
        times = [c.c_ulonglong() for _ in range(4)]
        check(_times(process, *[c.byref(t) for t in times]), "creationTimeUnknown")
        receipt["creationFileTime"] = times[0].value
        reason = "exited"
        parent_done = None
        while self.stats().active:
            if cancel.is_set():
                reason = "cancelled"
            elif monotonic() >= deadline:
                reason = "timeout"
            elif overflow():
                reason = "logOverflow"
            elif _wait(process, 0) == 0:
                if not self.stats().active:
                    break
                # Job accounting can lag process signalling. Still require zero active members.
                parent_done = parent_done or monotonic()
                if monotonic() - parent_done > .25:
                    reason = "childOutlivedParent"
            if reason != "exited":
                receipt["terminationRequested"] = reason
                check(_terminate(self.handle, 125), "terminationFailed")
                until = monotonic() + 5
                while self.stats().active and monotonic() < until:
                    sleep(.01)
                break
            sleep(.01)
        stats = self.stats()
        receipt.update(totalProcesses=stats.total, activeProcesses=stats.active)
        code = w.DWORD()
        check(stats.total >= 1 and stats.active == 0 and _wait(process, 1000) == 0
              and _exit(process, c.byref(code)), "terminationUnknown")
        receipt.update(exitCode=code.value, termination=reason)
